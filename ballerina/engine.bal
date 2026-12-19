// Copyright (c) 2020, WSO2 Inc. (http://www.wso2.org) All Rights Reserved.
//
// WSO2 Inc. licenses this file to you under the Apache License,
// Version 2.0 (the "License"); you may not use this file except
// in compliance with the License.
// You may obtain a copy of the License at
//
// http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing,
// software distributed under the License is distributed on an
// "AS IS" BASIS, WITHOUT WARRANTIES OR CONDITIONS OF ANY
// KIND, either express or implied.  See the License for the
// specific language governing permissions and limitations
// under the License.

import graphql.parser;

import ballerina/cache;
import ballerina/jballerina.java;
import ballerina/log;
import ballerina/uuid;

isolated class Engine {
    private final readonly & __Schema schema;
    private final int? maxQueryDepth;
    private final readonly & Interceptor[] interceptors;
    private final readonly & boolean isIntrospectionEnabled;
    private final readonly & boolean isValidationEnabled;
    private final cache:Cache? cache;
    private final readonly & ServerCacheConfig? cacheConfig;
    private final readonly & QueryComplexityConfig? queryComplexityConfig;
    private final readonly & boolean isDocumentCachingEnabled;
    private final cache:Cache? documentCache;
    private final readonly & map<map<__Field>> objectFields;
    private final int documentCacheSize;
    // Validated operations of cached documents. A prepared operation is reused with other variable values; `true`
    // means a later request may still prepare one, and `false` that none can be prepared.
    private final map<PreparedOperation|boolean> preparedOperations = {};

    isolated function init(string schemaString, int? maxQueryDepth, Service s,
            readonly & (readonly & Interceptor)[] interceptors, boolean introspection,
            boolean validation, ServerCacheConfig? cacheConfig = (),
            ServerCacheConfig? fieldCacheConfig = (), QueryComplexityConfig? queryComplexityConfig = (),
            DocumentCacheConfig? documentCacheConfig = ())
    returns Error? {
        if maxQueryDepth is int && maxQueryDepth < 1 {
            return error Error("Max query depth value must be a positive integer");
        }
        if queryComplexityConfig is QueryComplexityConfig {
            if queryComplexityConfig.maxComplexity < 0 {
                return error Error("Max complexity value must be greater than zero");
            }
            if queryComplexityConfig.defaultFieldComplexity < 0 {
                return error Error("Default field complexity value must be greater than zero");
            }
        }
        self.maxQueryDepth = maxQueryDepth;
        self.schema = check createSchema(schemaString);
        self.objectFields = getObjectFields(self.schema);
        self.interceptors = interceptors;
        self.isIntrospectionEnabled = introspection;
        self.isValidationEnabled = validation;
        self.cacheConfig = cacheConfig;
        self.queryComplexityConfig = queryComplexityConfig;
        self.isDocumentCachingEnabled = documentCacheConfig is DocumentCacheConfig && documentCacheConfig.enabled;
        self.cache = initCacheTable(cacheConfig, fieldCacheConfig);
        self.documentCache = initDocumentCacheTable(documentCacheConfig);
        self.documentCacheSize = documentCacheConfig is DocumentCacheConfig ? documentCacheConfig.maxSize : 0;
        self.addService(s);
    }

    isolated function getSchema() returns readonly & __Schema {
        return self.schema;
    }

    isolated function getFieldType(__Type parentType, parser:FieldNode fieldNode) returns __Type {
        return getFieldTypeFromObjectFields(parentType, self.objectFields, self.schema.types, fieldNode);
    }

    isolated function getInterceptors() returns (readonly & Interceptor)[] {
        return self.interceptors;
    }

    isolated function getValidation() returns readonly & boolean {
        return self.isValidationEnabled;
    }

    isolated function getCacheConfig() returns readonly & ServerCacheConfig? {
        return self.cacheConfig;
    }

    isolated function addToCache(string key, any value, decimal maxAge, boolean alreadyCached = false) returns any|error {
        if alreadyCached {
            return;
        }
        cache:Cache? cache = self.cache;
        if cache is cache:Cache {
            return cache.put(key, value, maxAge);
        }
        return error("Cache table not found. Caching functionality requires Ballerina version 2201.8.5 or newer.");
    }

    isolated function getFromCache(string key) returns any|error {
        cache:Cache? cache = self.cache;
        if cache is cache:Cache {
            return cache.get(key);
        }
        return error("Cache table not found. Caching functionality requires Ballerina version 2201.8.5 or newer.");
    }

    isolated function addToDocumentCache(string key, any value) returns error? {
        cache:Cache? cache = self.documentCache;
        if cache is cache:Cache {
            return cache.put(key, value);
        }
        return error("Document cache table not found. Document caching functionality requires Ballerina version 2201.9.6 or newer.");
    }

    isolated function getFromDocumentCache(string key) returns any|error {
        cache:Cache? cache = self.documentCache;
        if cache is cache:Cache {
            return cache.get(key);
        }
        return error("Document cache table not found. Document caching functionality requires Ballerina version 2201.9.6 or newer.");
    }

    isolated function validate(string documentString, string? operationName, map<json>? variables)
        returns parser:OperationNode|OutputObject {

        addObservabilityMetricsTags(GRAPHQL_OPERATION_NAME, operationName ?: GRPAHQL_ANONYMOUS_OPERATION);
        ParseResult|OutputObject result = self.parse(documentString);
        if result is OutputObject {
            addObservabilityMetricsTags(GRAPHQL_ERRORS, GRAPHQL_PARSING_ERROR);
            return result;
        }

        string? cacheKey = result.cacheKey;
        string? operationKey = cacheKey is string
            ? (operationName is string ? string `${operationName.length()}:${operationName}${cacheKey}` : "-" + cacheKey)
            : ();
        PreparedOperation|boolean? preparedOperation = ();
        if operationKey is string {
            lock {
                preparedOperation = self.preparedOperations[operationKey];
            }
        }
        if preparedOperation is PreparedOperation {
            parser:OperationNode? operationNode = getOperationWithVariables(preparedOperation, variables);
            if operationNode is parser:OperationNode {
                addObservabilityMetricsTags(GRAPHQL_OPERATION_TYPE, operationNode.getKind());
                return operationNode;
            }
        }
        OutputObject|parser:DocumentNode validationResult = self.validateDocument(result, operationName, variables);
        if validationResult is OutputObject {
            addObservabilityMetricsTags(GRAPHQL_ERRORS, GRAPHQL_VALIDATION_ERROR);
            return validationResult;
        }
        // Since unused operation nodes are removed from the Document node, it includes only the operation node
        // related to the currently executing operation. Hence directly access that node from here.
        parser:OperationNode operationNode = validationResult.getOperations()[0];
        if operationKey is string && (preparedOperation is () || preparedOperation is true) {
            PreparedOperation|boolean prepared = prepareOperation(operationNode, variables);
            if preparedOperation is () || prepared !is true {
                lock {
                    // The cache module does not report evictions, so an entry cannot leave with its document. The map
                    // is cleared as a whole at four times the document cache size, which bounds its memory; an
                    // operation still in use is prepared again on its next request.
                    if self.preparedOperations.length() >= self.documentCacheSize * 4 {
                        self.preparedOperations.removeAll();
                    }
                    self.preparedOperations[operationKey] = prepared;
                }
            }
        }
        addObservabilityMetricsTags(GRAPHQL_OPERATION_TYPE, operationNode.getKind());
        return operationNode;
    }

    isolated function getResult(parser:OperationNode operationNode, Context context, any|error result = ())
    returns OutputObject {
        map<()> removedNodes = {};
        map<parser:SelectionNode> modifiedSelections = {};
        DefaultDirectiveProcessorVisitor defaultDirectiveProcessor = new (self.schema, removedNodes);
        DuplicateFieldRemoverVisitor duplicateFieldRemover = new (removedNodes, modifiedSelections);

        parser:Visitor[] updatingVisitors = [
            defaultDirectiveProcessor,
            duplicateFieldRemover
        ];

        foreach parser:Visitor visitor in updatingVisitors {
            operationNode.accept(visitor);
        }

        ErrorDetail[]? errors = duplicateFieldRemover.getErrors();
        if errors is ErrorDetail[] {
            return getOutputObjectFromErrorDetail(errors);
        }

        OperationNodeModifierVisitor operationNodeModifier = new (modifiedSelections, removedNodes);
        operationNode.accept(operationNodeModifier);
        parser:OperationNode modifiedOperationNode = operationNodeModifier.getOperationNode();

        ExecutorVisitor executor = new (self, self.schema, context, result);
        modifiedOperationNode.accept(executor);
        OutputObject outputObject = executor.getOutput();
        ResponseFormatter responseFormatter = new (self.schema, self.objectFields);
        return responseFormatter.getCoercedOutputObject(outputObject, modifiedOperationNode);
    }

    isolated function cacheDocument(string key, parser:DocumentNode document) {
        error? cacheStatus = self.addToDocumentCache(key, document);
        if cacheStatus is error {
            log:printError("Failed to cache the document.", cacheStatus);
        }
    }

    isolated function parse(string documentString) returns ParseResult|OutputObject {
        if !self.isDocumentCachingEnabled {
            return parseDocument(documentString);
        }
        string cacheKey = generateDocumentCacheKey(documentString);
        any|error cached = self.getFromDocumentCache(cacheKey);
        if cached is parser:DocumentNode {
            return {document: cached, validationErrors: [], cacheKey};
        }
        ParseResult|OutputObject result = parseDocument(documentString);
        if result is ParseResult && result.validationErrors.length() == 0 {
            self.cacheDocument(cacheKey, result.document);
            result.cacheKey = cacheKey;
        }
        return result;
    }

    isolated function validateDocument(ParseResult parseResult, string? operationName, map<json>? variables)
    returns OutputObject|parser:DocumentNode {
        ErrorDetail[]|NodeModifierContext validationResult =
            self.parallellyValidateDocument(parseResult, operationName, variables);
        if validationResult is ErrorDetail[] {
            return getOutputObjectFromErrorDetail(validationResult);
        } else {
            DocumentNodeModifierVisitor documentNodeModifierVisitor = new (validationResult);
            parseResult.document.accept(documentNodeModifierVisitor);
            return documentNodeModifierVisitor.getDocumentNode();
        }
    }

    isolated function parallellyValidateDocument(ParseResult parseResult, string? operationName, map<json>? variables)
    returns ErrorDetail[]|NodeModifierContext {
        parser:DocumentNode document = parseResult.document;
        ErrorDetail[] validationErrors = [...parseResult.validationErrors];

        ErrorDetail|parser:OperationNode operationNode = self.getOperation(document, operationName);
        if operationNode is ErrorDetail {
            return [operationNode];
        }

        map<parser:FragmentNode> fragments = document.getFragments();
        final NodeModifierContext nodeModifierContext = new;
        ValidatorVisitor[] validators = [
            new FragmentCycleFinderVisitor(fragments, nodeModifierContext),
            new FragmentValidatorVisitor(fragments, nodeModifierContext)
        ];

        foreach ValidatorVisitor validator in validators {
            document.accept(validator);
            ErrorDetail[]? errors = validator.getErrors();
            if errors is ErrorDetail[] {
                validationErrors.push(...errors);
            }
        }

        final int? maxQueryDepth = self.maxQueryDepth;
        final readonly & __Schema schema = self.schema;
        final readonly & map<json>? vars = variables.cloneReadOnly();
        final boolean introspection = self.isIntrospectionEnabled;

        map<parser:OperationNode> operations = {};
        operations[operationNode.getName()] = operationNode;
        final parser:DocumentNode modifiedDocument = document.modifyWith(operations, document.getFragments());
        parseResult.document = modifiedDocument;

        worker queryDepthValidatorWorker returns ErrorDetail[] {
            QueryDepthValidatorVisitor validator = new (maxQueryDepth, nodeModifierContext);
            modifiedDocument.accept(validator);
            return validator.getErrors() ?: [];
        }

        worker queryComplexityValidatorWorker returns ErrorDetail[] {
            QueryComplexityConfig? queryComplexityConfig = self.queryComplexityConfig;
            if queryComplexityConfig is () {
                return [];
            }
            parser:OperationNode operation = modifiedDocument.getOperations()[0];
            QueryComplexityValidatorVisitor validator = new (self, schema, queryComplexityConfig, operation.getName(),
                nodeModifierContext);
            operation.accept(validator);
            return validator.getErrors() ?: [];
        }

        worker subscriptionValidatorWorker returns ErrorDetail[] {
            SubscriptionValidatorVisitor validator = new (nodeModifierContext);
            modifiedDocument.accept(validator);
            return validator.getErrors() ?: [];
        }

        worker directiveValidatorWorker returns ErrorDetail[] {
            DirectiveValidatorVisitor validator = new (schema, nodeModifierContext);
            modifiedDocument.accept(validator);
            return validator.getErrors() ?: [];
        }

        worker fieldAndVariableValidatorWorker returns ErrorDetail[] {
            ErrorDetail[] errors = [];
            ValidatorVisitor[] validatorVisitors = [
                new VariableValidatorVisitor(schema, vars, nodeModifierContext),
                new FieldValidatorVisitor(schema, nodeModifierContext)
            ];
            foreach ValidatorVisitor validator in validatorVisitors {
                modifiedDocument.accept(validator);
                ErrorDetail[]? visitorErrors = validator.getErrors();
                if visitorErrors is ErrorDetail[] {
                    errors.push(...visitorErrors);
                }
            }
            return errors;
        }

        worker introspectionValidatorWorker returns ErrorDetail[] {
            if introspection {
                return [];
            }
            IntrospectionValidatorVisitor validator = new (introspection, nodeModifierContext);
            modifiedDocument.accept(validator);
            return validator.getErrors() ?: [];
        }

        ErrorDetail[] errors = wait queryDepthValidatorWorker;
        validationErrors.push(...errors);
        errors = wait queryComplexityValidatorWorker;
        validationErrors.push(...errors);
        errors = wait subscriptionValidatorWorker;
        validationErrors.push(...errors);
        errors = wait directiveValidatorWorker;
        validationErrors.push(...errors);
        errors = wait fieldAndVariableValidatorWorker;
        validationErrors.push(...errors);
        errors = wait introspectionValidatorWorker;
        validationErrors.push(...errors);

        return validationErrors.length() > 0 ? validationErrors : nodeModifierContext;
    }

    isolated function getOperation(parser:DocumentNode document, string? operationName)
    returns ErrorDetail|parser:OperationNode {
        return selectOperation(document, operationName);
    }

    isolated function resolve(Context context, Field 'field, boolean executePrefetchMethod = true) returns anydata {
        parser:FieldNode fieldNode = 'field.getInternalNode();
        if executePrefetchMethod {
            service object {}? serviceObject = 'field.getServiceObject();
            if serviceObject is service object {} {
                string prefetchMethodName = getPrefetchMethodName(serviceObject, 'field)
                    ?: getDefaultPrefetchMethodName(fieldNode.getName());
                if self.hasPrefetchMethod(serviceObject, prefetchMethodName) {
                    handle? observerContext = ();
                    if tracingEnabled {
                        observerContext = addTracingInformation({
                            serviceName: prefetchMethodName,
                            operationType: 'field.getOperationType(),
                            operationName: 'field.getOperationType(),
                            resourcePath: prefetchMethodName,
                            fileName: "engine.bal",
                            startLine: 346,
                            startColumn: 21
                        });
                    }
                    anydata result = self.getResultFromPrefetchMethodExecution(context, 'field, serviceObject, prefetchMethodName);
                    stopTracing(observerContext);
                    return result;
                }
            }
        }

        (readonly & Interceptor)? interceptor = 'field.getNextInterceptor(self);
        __Type fieldType = 'field.getFieldType();
        readonly & string[] childArgHashes = (self.cache is cache:Cache) ?
            [...'field.getParentArgHashes(), generateArgHash('field.getInternalNode().getArguments())] :
            'field.getParentArgHashes();
        ResponseGenerator responseGenerator = new (self, context, fieldType, 'field.getPath(),
            'field.getCacheConfig(), childArgHashes, 'field.getCachePath()
        );
        handle? observerContext = ();
        do {
            if interceptor is readonly & Interceptor {
                string interceptorName = self.getInterceptorName(interceptor);
                if tracingEnabled {
                    observerContext = addTracingInformation({
                        serviceName: interceptorName,
                        operationType: 'field.getOperationType()
                    });
                }
                any|error result = self.executeInterceptor(interceptor, 'field, context);
                activateTracing(observerContext);
                anydata response = check validateInterceptorReturnValue(fieldType, result, interceptorName);
                stopTracing(observerContext);
                return response;
            }
            any fieldValue;
            parser:RootOperationType operationType = 'field.getOperationType();
            if 'field.isCacheEnabled() && operationType == parser:OPERATION_QUERY {
                string cacheName = string `${'field.getName()}.cache`;
                string cacheKey = 'field.getCacheKey();
                any|error cachedValue = self.getFromCache(cacheKey);
                if cachedValue is any {
                    service object {}? serviceObject = 'field.getServiceObject();
                    if serviceObject is service object {}
                            && self.getResourceMethod(serviceObject, 'field.getResourcePath()) != () {
                        if tracingEnabled {
                            observerContext = addTracingInformation({
                                serviceName: cacheName,
                                operationType,
                                operationName: operationType,
                                resourcePath: 'field.getName(),
                                fileName: "engine.bal",
                                startLine: 383,
                                startColumn: 17
                            });
                        }
                        addFieldMetric('field);
                    }
                    fieldValue = cachedValue;
                } else {
                    any|error fieldResult;
                    [fieldResult, observerContext] = self.getFieldValue(context, 'field, responseGenerator,
                            cacheName);
                    fieldValue = check fieldResult;
                    decimal maxAge = 'field.getCacheMaxAge();
                    boolean alreadyCached = 'field.isAlreadyCached();
                    if !alreadyCached && maxAge > 0d && fieldValue !is () {
                        _ = check self.addToCache(cacheKey, fieldValue, maxAge, alreadyCached);
                    }
                }
            } else {
                any|error fieldResult;
                [fieldResult, observerContext] = self.getFieldValue(context, 'field, responseGenerator);
                fieldValue = check fieldResult;
            }
            anydata response = responseGenerator.getResult(fieldValue, fieldNode);
            stopTracing(observerContext);
            return response;
        } on fail error errorValue {
            anydata result = responseGenerator.getResult(errorValue, fieldNode);
            stopTracing(observerContext, errorValue);
            return result;
        }
    }

    private isolated function getResultFromPrefetchMethodExecution(Context context, Field 'field,
            service object {} serviceObject, string prefetchMethodName) returns PlaceholderNode? {
        handle? prefetchMethodHandle = self.getMethod(serviceObject, prefetchMethodName);
        if prefetchMethodHandle is () {
            return ();
        }
        self.executePrefetchMethod(context, serviceObject, prefetchMethodHandle, 'field);
        string uuid = uuid:createType1AsString();
        Placeholder placeholder = new ('field);
        context.addUnresolvedPlaceholder(uuid, placeholder);
        return {__uuid: uuid};
    }

    isolated function resolveResourceMethod(Context context, Field 'field, ResponseGenerator responseGenerator,
            string? serviceName = ()) returns [any|error, handle?] {
        service object {}? serviceObject = 'field.getServiceObject();
        if serviceObject is service object {} {
            handle? resourceMethod = self.getResourceMethod(serviceObject, 'field.getResourcePath());
            if resourceMethod == () {
                return [self.resolveHierarchicalResource(context, 'field), ()];
            }
            handle? observerContext = ();
            if tracingEnabled {
                observerContext = addTracingInformation({
                    serviceName: serviceName ?: 'field.getName(),
                    operationType: 'field.getOperationType()
                });
            }
            addFieldMetric('field);
            any|error result = self.executeQueryResource(context, serviceObject, resourceMethod, 'field,
                    responseGenerator, self.isValidationEnabled);
            activateTracing(observerContext);
            return [result, observerContext];
        }
        return ['field.getFieldValue(), ()];
    }

    isolated function resolveRemoteMethod(Context context, Field 'field, ResponseGenerator responseGenerator,
            string? serviceName = ()) returns [any|error, handle?] {
        service object {}? serviceObject = 'field.getServiceObject();
        if serviceObject is service object {} {
            handle? observerContext = ();
            if tracingEnabled {
                observerContext = addTracingInformation({
                    serviceName: serviceName ?: 'field.getName(),
                    operationType: 'field.getOperationType()
                });
            }
            addFieldMetric('field);
            any|error result = self.executeMutationMethod(context, serviceObject, 'field, responseGenerator,
                    self.isValidationEnabled);
            activateTracing(observerContext);
            return [result, observerContext];
        }
        return ['field.getFieldValue(), ()];
    }

    isolated function resolveHierarchicalResource(Context context, Field 'field) returns anydata {
        if 'field.getInternalNode().getSelections().length() == 0 {
            return;
        }
        map<anydata> result = {};
        foreach parser:SelectionNode selection in 'field.getInternalNode().getSelections() {
            if selection is parser:FieldNode {
                self.getHierarchicalResult(context, 'field, selection, result);
            } else if selection is parser:FragmentNode {
                self.resolveHierarchicalResourceFromFragment(context, 'field, selection, result);
            }
        }
        return result;
    }

    isolated function resolveHierarchicalResourceFromFragment(Context context, Field 'field,
            parser:FragmentNode fragmentNode, map<anydata> result) {
        foreach parser:SelectionNode selection in fragmentNode.getSelections() {
            if selection is parser:FieldNode {
                self.getHierarchicalResult(context, 'field, selection, result);
            } else if selection is parser:FragmentNode {
                self.resolveHierarchicalResourceFromFragment(context, 'field, selection, result);
            }
        }
    }

    isolated function getHierarchicalResult(Context context, Field 'field, parser:FieldNode fieldNode,
            map<anydata> result) {
        string[] resourcePath = 'field.getResourcePath();
        readonly & (string|int)[] path = [...'field.getPath(), fieldNode.getName()];
        __Type parentType = 'field.getFieldType();
        __Type fieldType = self.getFieldType(parentType, fieldNode);
        readonly & (string|int)[] cachePath = [...'field.getCachePath(), fieldNode.getName()];
        Field selectionField = new (fieldNode, fieldType, parentType, 'field.getServiceObject(), path = path,
            resourcePath = resourcePath, cachePath = cachePath
        );
        anydata fieldValue = self.resolve(context, selectionField);
        result[fieldNode.getAlias()] = fieldValue is ErrorDetail ? () : fieldValue;
        _ = resourcePath.pop();
    }

    private isolated function getFieldValue(Context context, Field 'field, ResponseGenerator responseGenerator,
            string? serviceName = ()) returns [any|error, handle?] {
        if 'field.getOperationType() == parser:OPERATION_QUERY {
            return self.resolveResourceMethod(context, 'field, responseGenerator, serviceName);
        } else if 'field.getOperationType() == parser:OPERATION_MUTATION {
            return self.resolveRemoteMethod(context, 'field, responseGenerator, serviceName);
        }
        return ['field.getFieldValue(), ()];
    }

    isolated function invalidate(string path) returns error? {
        cache:Cache? cache = self.cache;
        if cache is cache:Cache {
            string[] keys = cache.keys().filter(isolated function(string key) returns boolean {
                return key.startsWith(string `${path}.`);
            });
            foreach string key in keys {
                _ = check cache.invalidate(key);
            }
        }
        return;
    }

    isolated function invalidateAll() returns error? {
        cache:Cache? cache = self.cache;
        if cache is cache:Cache {
            return cache.invalidateAll();
        }
        return;
    }

    isolated function addService(Service s) = @java:Method {
        'class: "io.ballerina.stdlib.graphql.runtime.engine.EngineUtils"
    } external;

    isolated function getService() returns Service = @java:Method {
        'class: "io.ballerina.stdlib.graphql.runtime.engine.EngineUtils"
    } external;

    isolated function getResourceMethod(service object {} serviceObject, string[] path)
    returns handle? = @java:Method {
        'class: "io.ballerina.stdlib.graphql.runtime.engine.Engine"
    } external;

    isolated function getMethod(service object {} serviceObject, string methodName)
    returns handle? = @java:Method {
        'class: "io.ballerina.stdlib.graphql.runtime.engine.Engine"
    } external;

    isolated function executeQueryResource(Context context, service object {} serviceObject, handle resourceMethod,
            Field 'field, ResponseGenerator responseGenerator, boolean validation)
    returns any|error = @java:Method {
        'class: "io.ballerina.stdlib.graphql.runtime.engine.Engine"
    } external;

    isolated function executeMutationMethod(Context context, service object {} serviceObject,
            Field 'field, ResponseGenerator responseGenerator, boolean validation) returns any|error = @java:Method {
        'class: "io.ballerina.stdlib.graphql.runtime.engine.Engine"
    } external;

    isolated function executeSubscriptionResource(Context context, service object {} serviceObject,
            Field 'field, ResponseGenerator responseGenerator, boolean validation) returns any|error = @java:Method {
        'class: "io.ballerina.stdlib.graphql.runtime.engine.Engine"
    } external;

    isolated function executeInterceptor(readonly & Interceptor interceptor, Field fieldNode, Context context)
    returns any|error = @java:Method {
        'class: "io.ballerina.stdlib.graphql.runtime.engine.Engine"
    } external;

    isolated function getInterceptorName(readonly & Interceptor interceptor) returns string = @java:Method {
        'class: "io.ballerina.stdlib.graphql.runtime.engine.Engine"
    } external;

    isolated function hasPrefetchMethod(service object {} serviceObject, string prefetchMethodName)
    returns boolean = @java:Method {
        'class: "io.ballerina.stdlib.graphql.runtime.engine.Engine"
    } external;

    isolated function executePrefetchMethod(Context context, service object {} serviceObject,
            handle prefetchMethodHandle, Field 'field) = @java:Method {
        'class: "io.ballerina.stdlib.graphql.runtime.engine.Engine"
    } external;
}
