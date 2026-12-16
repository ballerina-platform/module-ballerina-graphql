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

isolated function getOutputObjectFromErrorDetail(ErrorDetail|ErrorDetail[] errorDetail) returns OutputObject {
    if errorDetail is ErrorDetail {
        return {
            errors: [errorDetail]
        };
    }
    return {errors: errorDetail};
}

isolated function getErrorDetailFromError(parser:Error err) returns ErrorDetail {
    int line = err.detail()["line"];
    int column = err.detail()["column"];
    Location location = {line: line, column: column};
    return {
        message: err.message(),
        locations: [location]
    };
}

isolated function toErrorDetail(error err) returns ErrorDetail {
    ErrorDetail errorDetail = {message: err.message()};
    // An error whose detail is a `graphql:ErrorDetail`, such as a `graphql:ServiceError`, also gives its extensions.
    map<anydata|readonly> detail = err.detail();
    if detail is ErrorDetail {
        map<anydata>? extensions = detail?.extensions;
        if extensions is map<anydata> {
            errorDetail.extensions = extensions;
        }
    }
    return errorDetail;
}

isolated function validateInterceptorReturnValue(__Type 'type, any|error value, string interceptorName)
    returns anydata|error {
    if value is error|ErrorDetail {
        return value;
    } else if value is anydata && isValidReturnType('type, value) {
        return value;
    }
    string interceptorError = string `Invalid return type in Interceptor "${interceptorName}". ` +
                            string `Expected type ${getTypeNameFromType('type)}`;
    return error(interceptorError);
}

isolated function isValidReturnType(__Type 'type, anydata value) returns boolean {
    if 'type.kind is NON_NULL {
        if value is () {
            return false;
        }
        return isValidReturnType(unwrapNonNullype('type), value);
    } else if value is () {
        return true;
    } else if 'type.kind is ENUM && value is string {
        return true;
    } else if 'type.kind is LIST && (value is anydata[] || value is table<anydata>) {
        return true;
    } else if 'type.kind is OBJECT && value is map<anydata> {
        return true;
    } else if 'type.kind is SCALAR && value is Scalar {
        if getOfTypeName('type) == getTypeNameFromScalarValue(value) {
            return true;
        }
        return false;
    } else if 'type.kind is UNION|INTERFACE {
        __Type[] possibleTypes = <__Type[]>'type.possibleTypes;
        boolean isValidType = false;
        foreach __Type possibleType in possibleTypes {
            isValidType = isValidReturnType(possibleType, value);
            if isValidType {
                break;
            }
        }
        return isValidType;
    }
    return false;
}

isolated function getFieldObject(parser:FieldNode fieldNode, parser:RootOperationType operationType, __Schema schema,
        Engine engine, any|error fieldValue = ()) returns Field {
    readonly & (string|int)[] path = [fieldNode.getAlias()];
    readonly & (string|int)[] cachePath = [fieldNode.getName()];
    string operationTypeName = getOperationTypeNameFromOperationType(operationType);
    __Type parentType = <__Type>getTypeFromTypeArray(schema.types, operationTypeName);
    __Type fieldType = getFieldTypeFromParentType(parentType, schema.types, fieldNode);
    string parentArgHashes = generateArgHash(fieldNode.getArguments());
    return new (fieldNode, fieldType, parentType, engine.getService(), path, operationType, fieldValue = fieldValue,
        cacheConfig = engine.getCacheConfig(), parentArgHashes = [parentArgHashes], cachePath = cachePath
    );
}

isolated function createSchema(string schemaString) returns readonly & __Schema|Error
= @java:Method {
    'class: "io.ballerina.stdlib.graphql.runtime.engine.Engine"
} external;

isolated function isMap(map<any> value) returns boolean = @java:Method {
    'class: "io.ballerina.stdlib.graphql.runtime.engine.EngineUtils"
} external;

isolated function getTypeNameFromValue(any value) returns string = @java:Method {
    'class: "io.ballerina.stdlib.graphql.runtime.engine.EngineUtils"
} external;

# Obtains the schema representation of a federated subgraph, expressed in the SDL format.
# + encodedSchemaString - Compile time auto generated schema
# + return - Subgraph schema in SDL format as a string on success, or an error otherwise
public isolated function getSdlString(string encodedSchemaString)
returns string|error = @java:Method {
    'class: "io.ballerina.stdlib.graphql.runtime.engine.EngineUtils"
} external;

isolated function getDefaultPrefetchMethodName(string fieldName) returns string {
    if fieldName.length() == 0 {
        return fieldName;
    }
    int first = fieldName.getCodePoint(0);
    if first < LOWERCASE_A_CODE_POINT || first > LOWERCASE_Z_CODE_POINT {
        return fieldName;
    }
    return DEFAULT_PREFETCH_METHOD_NAME_PREFIX + fieldName.substring(0, 1).toUpperAscii() + fieldName.substring(1);
}

isolated function initCacheTable(ServerCacheConfig? operationCacheConfig, ServerCacheConfig? fieldCacheConfig)
returns cache:Cache? {
    if operationCacheConfig is ServerCacheConfig && operationCacheConfig.enabled {
        return new ({capacity: operationCacheConfig.maxSize, evictionFactor: 0.2, defaultMaxAge: operationCacheConfig.maxAge});
    } else if fieldCacheConfig is ServerCacheConfig && fieldCacheConfig.enabled {
        return new ({capacity: fieldCacheConfig.maxSize, evictionFactor: 0.2, defaultMaxAge: fieldCacheConfig.maxAge});
    }
    return;
}

isolated function initDocumentCacheTable(DocumentCacheConfig? documentCacheConfig) returns cache:Cache? {
    if documentCacheConfig is DocumentCacheConfig && documentCacheConfig.enabled {
        return new ({capacity: documentCacheConfig.maxSize, evictionFactor: 0.2, defaultMaxAge: -1});
    }
    return;
}

// The key is a SHA-256 digest of the standardized document, so it has a fixed length however large the document is.
// It stays the same when only the formatting changes, and differs for any other change.
isolated function generateDocumentCacheKey(string document) returns string = @java:Method {
    'class: "io.ballerina.stdlib.graphql.runtime.engine.EngineUtils",
    name: "getDocumentCacheKey"
} external;

isolated function parseDocument(string documentString) returns ParseResult|OutputObject {
    parser:Parser parser = new (documentString);
    parser:DocumentNode|parser:Error parseResult = parser.parse();
    if parseResult is parser:DocumentNode {
        return {document: parseResult, validationErrors: parser.getErrors()};
    }
    ErrorDetail errorDetail = getErrorDetailFromError(<parser:Error>parseResult);
    return getOutputObjectFromErrorDetail(errorDetail);
}

// Returns a form of the document that stays the same when only its white space, commas, comments or line endings
// change. String and block string values are kept as they are.
isolated function getStandardizeDocument(string document) returns string = @java:Method {
    'class: "io.ballerina.stdlib.graphql.runtime.engine.EngineUtils"
} external;

isolated function hasRecordReturnType(service object {} serviceObject, string[] path)
    returns boolean = @java:Method {
    'class: "io.ballerina.stdlib.graphql.runtime.engine.Engine"
} external;

isolated function isRecordWithNoOptionalFields(any|error value) returns boolean = @java:Method {
    'class: "io.ballerina.stdlib.graphql.runtime.engine.EngineUtils"
} external;

isolated function getFieldComplexity(Engine engine, string coordinate) returns int|Error = @java:Method {
    'class: "io.ballerina.stdlib.graphql.runtime.engine.EngineUtils"
} external;

isolated function analyzeServices(Service[] services) = @java:Method {
    'class: "io.ballerina.stdlib.graphql.runtime.engine.EngineUtils"
} external;

isolated function getObjectFields(readonly & __Schema schema) returns readonly & map<map<__Field>> {
    map<map<__Field>> objectFields = {};
    foreach __Type 'type in schema.types {
        string? typeName = 'type.name;
        __Field[]? fields = 'type.fields;
        if 'type.kind != OBJECT || typeName is () || fields is () {
            continue;
        }
        map<__Field> fieldsByName = {};
        foreach __Field 'field in fields {
            if !fieldsByName.hasKey('field.name) {
                fieldsByName['field.name] = 'field;
            }
        }
        objectFields[typeName] = fieldsByName;
    }
    return objectFields.cloneReadOnly();
}

isolated function getFieldTypeFromObjectFields(__Type parentType, readonly & map<map<__Field>> objectFields,
        __Type[] typeArray, parser:FieldNode fieldNode) returns __Type {
    // Only the list and non-null types wrap another type, and only object types are in the map.
    __Type objectType = parentType;
    __Type? ofType = objectType.ofType;
    while ofType is __Type {
        objectType = ofType;
        ofType = objectType.ofType;
    }
    string? typeName = objectType.name;
    if typeName is string {
        map<__Field>? fields = objectFields[typeName];
        __Field? 'field = fields is () ? () : fields[fieldNode.getName()];
        if 'field is __Field {
            return 'field.'type;
        }
    }
    return getFieldTypeFromParentType(parentType, typeArray, fieldNode);
}

// Returns `false` when the operation cannot be reused with other variable values: a variable is used in a directive,
// inside a list or an input object, or is not of an `Int`, `String` or `Boolean` type. Returns `true` when this
// request does not give each variable such a value, but a later one may.
isolated function prepareOperation(parser:OperationNode operation, map<json>? variables)
        returns PreparedOperation|boolean {
    map<parser:VariableNode> definitions = operation.getVaribleDefinitions();
    map<json> values = variables ?: {};
    if values.length() != definitions.length() {
        return true;
    }
    foreach string name in definitions.keys() {
        if values[name] !is int|string|boolean {
            return true;
        }
    }
    map<parser:ArgumentType> kinds = {};
    if hasVariableInDirectives(operation.getDirectives())
            || !addVariableKinds(operation.getSelections(), values, kinds)
            || kinds.length() != definitions.length() {
        return false;
    }
    return {operation, variables: kinds.cloneReadOnly()};
}

isolated function addVariableKinds(parser:SelectionNode[] selections, map<json> values,
        map<parser:ArgumentType> kinds) returns boolean {
    foreach parser:SelectionNode selection in selections {
        if hasVariableInDirectives(selection.getDirectives()) {
            return false;
        }
        if selection is parser:FieldNode {
            foreach parser:ArgumentNode argument in selection.getArguments() {
                string? name = argument.getVariableName();
                if !argument.isVariableDefinition() || name is () {
                    if hasVariableInValue(argument.getValue()) {
                        return false;
                    }
                    continue;
                }
                parser:ArgumentType kind = argument.getKind();
                parser:ArgumentType? knownKind = kinds[name];
                // The value in the validated operation must be the given one, not a coerced one.
                if !isValueOfKind(argument.getVariableValue(), kind) || !isValueOfKind(values[name], kind)
                        || (knownKind is parser:ArgumentType && knownKind != kind) {
                    return false;
                }
                kinds[name] = kind;
            }
        }
        if !addVariableKinds(selection.getSelections(), values, kinds) {
            return false;
        }
    }
    return true;
}

isolated function hasVariableInDirectives(parser:DirectiveNode[] directives) returns boolean {
    foreach parser:DirectiveNode directive in directives {
        foreach parser:ArgumentNode argument in directive.getArguments() {
            if argument.isVariableDefinition() || hasVariableInValue(argument.getValue()) {
                return true;
            }
        }
    }
    return false;
}

isolated function hasVariableInValue(parser:ArgumentValue|parser:ArgumentValue[] value) returns boolean {
    if value is parser:ArgumentNode {
        return value.isVariableDefinition() || hasVariableInValue(value.getValue());
    }
    if value is parser:ArgumentValue[] {
        foreach parser:ArgumentValue item in value {
            if hasVariableInValue(item) {
                return true;
            }
        }
    }
    return false;
}

isolated function isValueOfKind(json value, parser:ArgumentType kind) returns boolean {
    match kind {
        parser:T_INT => {
            return value is int;
        }
        parser:T_STRING => {
            return value is string;
        }
        parser:T_BOOLEAN => {
            return value is boolean;
        }
    }
    return false;
}

// Returns `()` when a variable has no value, or a value of another kind than the operation was prepared with.
isolated function getOperationWithVariables(PreparedOperation prepared, map<json>? variables)
        returns parser:OperationNode? {
    map<json> values = variables ?: {};
    if values.length() != prepared.variables.length() {
        return;
    }
    foreach string name in prepared.variables.keys() {
        if !isValueOfKind(values[name], prepared.variables.get(name)) {
            return;
        }
    }
    parser:OperationNode operation = prepared.operation;
    parser:SelectionNode[]? selections = getSelectionsWithVariables(operation.getSelections(), values);
    return selections is () ? operation : operation.modifyWithSelections(selections);
}

// Returns `()` when no selection holds a variable.
isolated function getSelectionsWithVariables(parser:SelectionNode[] selections, map<json> values)
        returns parser:SelectionNode[]? {
    parser:SelectionNode[]? modifiedSelections = ();
    foreach int i in 0 ..< selections.length() {
        parser:SelectionNode selection = selections[i];
        parser:SelectionNode? modifiedSelection = ();
        if selection is parser:FieldNode {
            modifiedSelection = getFieldWithVariables(selection, values);
        } else if selection is parser:FragmentNode {
            parser:SelectionNode[]? fragmentSelections = getSelectionsWithVariables(selection.getSelections(), values);
            if fragmentSelections is parser:SelectionNode[] {
                modifiedSelection = selection.modifyWithSelections(fragmentSelections);
            }
        }
        if modifiedSelections is parser:SelectionNode[] {
            modifiedSelections.push(modifiedSelection ?: selection);
        } else if modifiedSelection is parser:SelectionNode {
            parser:SelectionNode[] updatedSelections = [];
            foreach int j in 0 ..< i {
                updatedSelections.push(selections[j]);
            }
            updatedSelections.push(modifiedSelection);
            modifiedSelections = updatedSelections;
        }
    }
    return modifiedSelections;
}

isolated function getFieldWithVariables(parser:FieldNode fieldNode, map<json> values) returns parser:FieldNode? {
    parser:ArgumentNode[] arguments = fieldNode.getArguments();
    parser:ArgumentNode[]? modifiedArguments = ();
    foreach parser:ArgumentNode argument in arguments {
        if argument.isVariableDefinition() {
            parser:ArgumentNode[] updatedArguments = [];
            foreach parser:ArgumentNode item in arguments {
                string? name = item.getVariableName();
                if item.isVariableDefinition() && name is string {
                    // The compiler crashes when this call is an argument of `push`; see
                    // https://github.com/ballerina-platform/ballerina-lang/issues/39764.
                    parser:ArgumentNode modifiedItem = item.modifyWith(variableValue = values.get(name));
                    updatedArguments.push(modifiedItem);
                } else {
                    updatedArguments.push(item);
                }
            }
            modifiedArguments = updatedArguments;
            break;
        }
    }
    parser:SelectionNode[]? selections = getSelectionsWithVariables(fieldNode.getSelections(), values);
    if modifiedArguments is () && selections is () {
        return;
    }
    return fieldNode.modifyWith(modifiedArguments ?: arguments, selections ?: fieldNode.getSelections(),
            fieldNode.getDirectives());
}
