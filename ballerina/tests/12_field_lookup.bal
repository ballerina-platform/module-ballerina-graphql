// Copyright (c) 2026, WSO2 LLC. (http://www.wso2.org).
//
// WSO2 LLC. licenses this file to you under the Apache License,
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

import ballerina/test;
import graphql.parser;

final readonly & __Type lookupStringType = {kind: SCALAR, name: STRING};
final readonly & __Type lookupIntType = {kind: SCALAR, name: "Int"};
final readonly & __Type lookupNonNullIntType = {kind: NON_NULL, ofType: lookupIntType};
final readonly & __Type lookupNonNullStringType = {kind: NON_NULL, ofType: lookupStringType};

// The second `title` field has another type, so a test can tell which of the two is found.
final readonly & __Type lookupBookType = {
    kind: OBJECT,
    name: "Book",
    fields: [
        {name: "id", args: [], 'type: lookupNonNullIntType},
        {name: "title", args: [], 'type: lookupStringType},
        {name: "title", args: [], 'type: lookupIntType}
    ]
};

final readonly & __Type lookupAuthorType = {
    kind: OBJECT,
    name: "Author",
    fields: [
        {name: "id", args: [], 'type: lookupStringType},
        {name: "name", args: [], 'type: lookupStringType}
    ]
};

// The field of the interface has a description, so a test can tell it from the field of `Author`.
final readonly & __Type lookupNamedType = {
    kind: INTERFACE,
    name: "Named",
    fields: [{name: "name", description: "The name", args: [], 'type: lookupStringType}],
    possibleTypes: [lookupAuthorType]
};

final readonly & __Type lookupItemType = {
    kind: UNION,
    name: "Item",
    possibleTypes: [lookupBookType, lookupAuthorType]
};

final readonly & __Type lookupQueryType = {
    kind: OBJECT,
    name: QUERY_TYPE_NAME,
    fields: [{name: "book", args: [], 'type: lookupBookType}]
};

final readonly & __Type lookupSchemaType = {kind: OBJECT, name: SCHEMA_TYPE_NAME, fields: []};
final readonly & __Type lookupTypeType = {kind: OBJECT, name: TYPE_TYPE_NAME, fields: []};

// This type is not in the schema, so it is not in the map.
final readonly & __Type lookupNoteType = {
    kind: OBJECT,
    name: "Note",
    fields: [{name: "text", args: [], 'type: lookupStringType}]
};

final readonly & __Schema lookupSchema = {
    queryType: lookupQueryType,
    types: [
        lookupStringType, lookupIntType, lookupBookType, lookupAuthorType, lookupNamedType, lookupItemType,
        lookupQueryType, lookupSchemaType, lookupTypeType
    ]
};

@test:Config {
    groups: ["field_lookup", "unit"]
}
function testGetObjectFields() {
    map<map<__Field>> objectFields = getObjectFields(lookupSchema);
    test:assertEquals(objectFields.keys(), ["Book", "Author", QUERY_TYPE_NAME, SCHEMA_TYPE_NAME, TYPE_TYPE_NAME]);
    map<__Field> bookFields = objectFields.get("Book");
    test:assertEquals(bookFields.keys(), ["id", "title"]);
    test:assertEquals(bookFields.get("title").'type, lookupStringType);
}

@test:Config {
    groups: ["field_lookup", "unit"],
    dataProvider: fieldLookupTypeProvider
}
function testGetFieldTypeFromObjectFields(__Type parentType, string fieldName, __Type expectedType) returns error? {
    parser:FieldNode fieldNode = check getLookupFieldNode(fieldName);
    __Type fieldType = getFieldTypeFromObjectFields(parentType, getObjectFields(lookupSchema), lookupSchema.types,
        fieldNode);
    test:assertEquals(fieldType, expectedType);
}

function fieldLookupTypeProvider() returns map<[__Type, string, __Type]> {
    return {
        "object": [lookupBookType, "id", lookupNonNullIntType],
        "duplicate field": [lookupBookType, "title", lookupStringType],
        "non-null parent": [{kind: NON_NULL, ofType: lookupBookType}, "id", lookupNonNullIntType],
        "list parent": [
            {kind: NON_NULL, ofType: {kind: LIST, ofType: {kind: NON_NULL, ofType: lookupBookType}}},
            "title",
            lookupStringType
        ],
        "interface": [lookupNamedType, "name", lookupStringType],
        "interface, field of a possible type": [lookupNamedType, "id", lookupStringType],
        "union": [lookupItemType, "id", lookupNonNullIntType],
        "union, field of the second type": [lookupItemType, "name", lookupStringType],
        "__typename": [lookupBookType, TYPE_NAME_FIELD, lookupNonNullStringType],
        "__schema": [lookupQueryType, SCHEMA_FIELD, lookupSchemaType],
        "__type": [lookupQueryType, TYPE_FIELD, lookupTypeType],
        "type not in the map": [lookupNoteType, "text", lookupStringType]
    };
}

@test:Config {
    groups: ["field_lookup", "unit"],
    dataProvider: fieldLookupFieldProvider
}
function testResponseFormatterGetField(__Type parentType, string fieldName, string? onType, __Field expectedField) {
    ResponseFormatter responseFormatter = new (lookupSchema, getObjectFields(lookupSchema));
    test:assertEquals(responseFormatter.getField(parentType, fieldName, onType), expectedField);
}

function fieldLookupFieldProvider() returns map<[__Type, string, string?, __Field]> {
    return {
        "object": [lookupBookType, "id", (), {name: "id", args: [], 'type: lookupNonNullIntType}],
        "duplicate field": [lookupBookType, "title", (), {name: "title", args: [], 'type: lookupStringType}],
        "interface": [
            lookupNamedType,
            "name",
            "Author",
            {name: "name", description: "The name", args: [], 'type: lookupStringType}
        ],
        "union": [lookupItemType, "name", "Author", {name: "name", args: [], 'type: lookupStringType}],
        "__typename": [
            lookupBookType,
            TYPE_NAME_FIELD,
            (),
            {name: TYPE_NAME_FIELD, args: [], 'type: lookupNonNullStringType}
        ],
        "__schema": [lookupQueryType, SCHEMA_FIELD, (), {name: SCHEMA_FIELD, args: [], 'type: lookupSchemaType}],
        "__type": [
            lookupQueryType,
            TYPE_FIELD,
            (),
            {name: TYPE_FIELD, args: [{name: NAME_ARGUMENT, 'type: lookupNonNullStringType}], 'type: lookupTypeType}
        ],
        "type not in the map": [lookupNoteType, "text", (), {name: "text", args: [], 'type: lookupStringType}]
    };
}

isolated function getLookupFieldNode(string fieldName) returns parser:FieldNode|error {
    parser:DocumentNode documentNode = check getDocumentNode(string `{ ${fieldName} }`);
    return <parser:FieldNode>getSelectionNodesFromDocumentNode(documentNode)[0];
}
