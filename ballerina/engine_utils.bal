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
import ballerina/crypto;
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

isolated function generateDocumentCacheKey(string document) returns string {
    string standardizeDocument = getStandardizeDocument(document);
    byte[] hash = crypto:hashMd5(standardizeDocument.toBytes());
    return hash.toBase64();
}

// A normalized key is a Base64 hash, which never starts with `#`, so the two kinds of key cannot clash.
isolated function getDocumentTextCacheKey(string document) returns string => "#" + document;

isolated function parseDocument(string documentString) returns ParseResult|OutputObject {
    parser:Parser parser = new (documentString);
    parser:DocumentNode|parser:Error parseResult = parser.parse();
    if parseResult is parser:DocumentNode {
        return {document: parseResult, validationErrors: parser.getErrors()};
    }
    ErrorDetail errorDetail = getErrorDetailFromError(<parser:Error>parseResult);
    return getOutputObjectFromErrorDetail(errorDetail);
}

isolated function getStandardizeDocument(string document) returns string {
    int[] codePoints = document.toCodePointInts();
    string[] segments = [];
    int previousCodePoint = -1;
    boolean isAfterIgnoredText = false;
    int index = 0;
    while index < codePoints.length() {
        int codePoint = codePoints[index];
        if codePoint == HASH_CODE_POINT {
            index = getCommentEnd(codePoints, index);
            isAfterIgnoredText = true;
        } else if isWhiteSpaceOrLineTerminator(codePoint) {
            index += 1;
            isAfterIgnoredText = true;
        } else {
            // White space and comments are dropped. A comma takes their place after a name, number, string, `}` or
            // `]` when a name, number or string follows, so no two tokens run together.
            if isAfterIgnoredText && needsSeparator(previousCodePoint, codePoint) {
                segments.push(",");
            }
            int segmentEnd = getSegmentEnd(codePoints, index);
            segments.push(document.substring(index, segmentEnd));
            previousCodePoint = codePoints[segmentEnd - 1];
            isAfterIgnoredText = false;
            index = segmentEnd;
        }
    }
    return string:'join("", ...segments);
}

isolated function getCommentEnd(int[] codePoints, int startIndex) returns int {
    int index = startIndex;
    while index < codePoints.length() && !isLineTerminator(codePoints[index]) {
        index += 1;
    }
    return index;
}

isolated function getSegmentEnd(int[] codePoints, int startIndex) returns int {
    int index = startIndex;
    while index < codePoints.length() && codePoints[index] != HASH_CODE_POINT
        && !isWhiteSpaceOrLineTerminator(codePoints[index]) {
        index = codePoints[index] == QUOTE_CODE_POINT ? getStringEnd(codePoints, index) : index + 1;
    }
    return index;
}

isolated function getStringEnd(int[] codePoints, int startIndex) returns int {
    if isTripleQuote(codePoints, startIndex) {
        int index = startIndex + 3;
        while index < codePoints.length() {
            if isTripleQuote(codePoints, index) {
                return index + 3;
            }
            // An escaped triple quote does not end a block string.
            index += codePoints[index] == BACKSLASH_CODE_POINT && isTripleQuote(codePoints, index + 1) ? 4 : 1;
        }
        return codePoints.length();
    }
    int index = startIndex + 1;
    while index < codePoints.length() {
        int codePoint = codePoints[index];
        if codePoint == QUOTE_CODE_POINT {
            return index + 1;
        }
        index += codePoint == BACKSLASH_CODE_POINT ? 2 : 1;
    }
    return codePoints.length();
}

isolated function isTripleQuote(int[] codePoints, int index) returns boolean =>
    index + 2 < codePoints.length() && codePoints[index] == QUOTE_CODE_POINT
        && codePoints[index + 1] == QUOTE_CODE_POINT && codePoints[index + 2] == QUOTE_CODE_POINT;

isolated function needsSeparator(int previousCodePoint, int nextCodePoint) returns boolean =>
    (isNameOrNumberCodePoint(previousCodePoint)
        || previousCodePoint is QUOTE_CODE_POINT|CLOSE_BRACKET_CODE_POINT|CLOSE_BRACE_CODE_POINT)
    && (isNameOrNumberCodePoint(nextCodePoint) || nextCodePoint == QUOTE_CODE_POINT);

isolated function isNameOrNumberCodePoint(int codePoint) returns boolean =>
    (codePoint >= 48 && codePoint <= 57) || (codePoint >= 65 && codePoint <= 90) || codePoint == 95
        || (codePoint >= 97 && codePoint <= 122);

isolated function isWhiteSpaceOrLineTerminator(int codePoint) returns boolean =>
    codePoint is TAB_CODE_POINT|SPACE_CODE_POINT || isLineTerminator(codePoint);

isolated function isLineTerminator(int codePoint) returns boolean =>
    codePoint is LINE_FEED_CODE_POINT|CARRIAGE_RETURN_CODE_POINT;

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
