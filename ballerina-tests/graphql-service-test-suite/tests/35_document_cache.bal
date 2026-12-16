// Copyright (c) 2026, WSO2 LLC. (http://www.wso2.com).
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

import ballerina/graphql_test_common as common;
import ballerina/test;

const DOCUMENT_CACHE_URL = "http://localhost:9091/document_cache";
const NO_DOCUMENT_CACHE_URL = "http://localhost:9091/no_document_cache";
const BOOK_BY_ID = "query Book($id: Int!) { book(id: $id) { id title } }";

@test:Config {
    groups: ["document_cache"]
}
isolated function testCachedDocumentWithDifferentVariables() returns error? {
    foreach int id in [3, 4, 5] {
        json actualPayload = check common:getJsonPayloadFromService(DOCUMENT_CACHE_URL, BOOK_BY_ID, {id});
        common:assertJsonValuesWithOrder(actualPayload, {data: {book: {id, title: "Dune"}}});
    }
}

@test:Config {
    groups: ["document_cache"],
    dependsOn: [testCachedDocumentWithDifferentVariables]
}
isolated function testCachedDocumentWithInvalidVariable() returns error? {
    json actualPayload = check common:getJsonPayloadFromService(DOCUMENT_CACHE_URL, BOOK_BY_ID, {id: "three"});
    json expectedPayload = {
        errors: [
            {
                message: string `Variable id expected value of type "Int!", found three`,
                locations: [{line: 1, column: 35}]
            }
        ]
    };
    common:assertJsonValuesWithOrder(actualPayload, expectedPayload);
}

@test:Config {
    groups: ["document_cache"],
    dependsOn: [testCachedDocumentWithDifferentVariables]
}
isolated function testCachedDocumentWithDifferentFormatting() returns error? {
    string document = string `query Book($id: Int!) {
        # The document of BOOK_BY_ID, formatted differently
        book(id: $id) {
            id
            title
        }
    }`;
    foreach int id in [6, 7] {
        json actualPayload = check common:getJsonPayloadFromService(DOCUMENT_CACHE_URL, document, {id});
        common:assertJsonValuesWithOrder(actualPayload, {data: {book: {id, title: "Dune"}}});
    }
}

@test:Config {
    groups: ["document_cache"]
}
isolated function testCachedDocumentExceedingQueryDepth() returns error? {
    string document = "{ book(id: 1) { author { name } } }";
    foreach int i in 0 ..< 2 {
        json actualPayload = check common:getJsonPayloadFromService(DOCUMENT_CACHE_URL, document);
        json expectedPayload = {
            errors: [
                {
                    message: "Query has depth of 3, which exceeds max depth of 2",
                    locations: [{line: 1, column: 1}]
                }
            ]
        };
        common:assertJsonValuesWithOrder(actualPayload, expectedPayload);
    }
}

@test:Config {
    groups: ["document_cache"]
}
isolated function testCachedDocumentWithTwoOperations() returns error? {
    string document = "query A { book(id: 1) { id } } query B { book(id: 2) { title } }";
    foreach int i in 0 ..< 2 {
        json actualPayload = check common:getJsonPayloadFromService(DOCUMENT_CACHE_URL, document, operationName = "A");
        common:assertJsonValuesWithOrder(actualPayload, {data: {book: {id: 1}}});
        actualPayload = check common:getJsonPayloadFromService(DOCUMENT_CACHE_URL, document, operationName = "B");
        common:assertJsonValuesWithOrder(actualPayload, {data: {book: {title: "Dune"}}});
    }
}

@test:Config {
    groups: ["document_cache"]
}
isolated function testCachedDocumentWithEmptyOperationName() returns error? {
    string document = "query A { book(id: 9) { id } }";
    foreach string? operationName in [(), "", (), ""] {
        json actualPayload = check common:getJsonPayloadFromService(DOCUMENT_CACHE_URL, document,
                operationName = operationName);
        json expectedPayload = check common:getJsonPayloadFromService(NO_DOCUMENT_CACHE_URL, document,
                operationName = operationName);
        test:assertEquals(actualPayload, expectedPayload, string `Operation name: ${operationName.toString()}`);
    }
}

@test:Config {
    groups: ["document_cache"]
}
isolated function testCachedDocumentWithUnknownOperationName() returns error? {
    string document = "query X($id: Int!) { book(id: $id) { id } }";
    // Each request's text and operation name, joined by a new line, give the same string.
    string unknownName = "#c\nX";
    json actualPayload = check common:getJsonPayloadFromService(DOCUMENT_CACHE_URL, document + "\n#c", {id: 1},
        operationName = "X");
    common:assertJsonValuesWithOrder(actualPayload, {data: {book: {id: 1}}});
    actualPayload = check common:getJsonPayloadFromService(DOCUMENT_CACHE_URL, document, {id: 1},
        operationName = unknownName);
    json expectedPayload = {
        errors: [
            {
                message: string `Unknown operation named "${unknownName}".`,
                locations: []
            }
        ]
    };
    common:assertJsonValuesWithOrder(actualPayload, expectedPayload);
}

@test:Config {
    groups: ["document_cache"],
    dataProvider: dataProviderCachedDocumentVariables
}
isolated function testCachedDocumentMatchesUncached(string document, map<json>?[] variableSets) returns error? {
    foreach int i in 0 ..< 2 {
        foreach map<json>? variables in variableSets {
            json actualPayload = check common:getJsonPayloadFromService(DOCUMENT_CACHE_URL, document, variables);
            json expectedPayload = check common:getJsonPayloadFromService(NO_DOCUMENT_CACHE_URL, document, variables);
            test:assertEquals(actualPayload, expectedPayload, string `Variables: ${variables.toString()}`);
        }
    }
}

function dataProviderCachedDocumentVariables() returns [string, map<json>?[]][] {
    return [
        [
            "query Book($id: Int!) { book(id: $id) { id } }",
            [{id: 3}, {id: 4}, {id: "four"}, {}, {id: ()}, {id: 5.5}, (), {id: 6, other: 1}, {id: 7}]
        ],
        [
            "query Greet($name: String!, $loud: Boolean!) { greet(name: $name, loud: $loud) }",
            [{name: "Ann", loud: false}, {name: "Bob", loud: true}, {name: "Cid"}, {name: 1, loud: true},
                {name: "Dee", loud: "yes"}, {name: "Eve", loud: false}]
        ],
        [
            "query Book($id: Int!, $withTitle: Boolean!) { book(id: $id) { id title @include(if: $withTitle) } }",
            [{id: 1, withTitle: true}, {id: 2, withTitle: false}, {id: 3, withTitle: true}]
        ],
        ["query Book($id: Int = 2) { book(id: $id) { id } }", [(), {id: 4}, {}, {id: 5}, {id: ()}]],
        ["query Books($id: Int!) { first: book(id: $id) { id } second: book(id: $id) { title } }", [{id: 1}, {id: 2}]],
        [
            "query Book($id: Int!) { ...BookById } fragment BookById on Query { book(id: $id) { id } }",
            [{id: 1}, {id: 2}]
        ],
        ["query Count($n: Int) { count(n: $n) }", [{n: 1}, {n: ()}, {}, {n: 2}]],
        ["{ book(id: 8) { id title } }", [(), {}]],
        ["query Book($id: Int!) { book(id: $id) { id author { name } } }", [{id: 1}, {id: 2}]],
        ["query Key($key: ID!) { key(key: $key) }", [{key: "a"}, {key: 1}, {key: "b"}, {key: 2}]],
        ["query Half($x: Float!) { half(x: $x) }", [{x: 1}, {x: 2.5}, {x: 3}, {x: "four"}]],
        ["query Price($amount: Decimal!) { price(amount: $amount) }", [{amount: 1}, {amount: 2.5}, {amount: 3}]],
        [
            "query Shelf($shelf: CachedShelf!) { shelf(shelf: $shelf) }",
            [{shelf: "FICTION"}, {shelf: "POETRY"}, {shelf: "OTHER"}]
        ],
        ["query Total($counts: [Int!]!) { total(counts: $counts) }", [{counts: [1, 2]}, {counts: [3]}, {counts: 4}]],
        ["query Total($n: Int!) { total(counts: [$n, 2]) }", [{n: 1}, {n: 5}]],
        [
            "query Describe($book: CachedBookInput!) { describe(book: $book) }",
            [{book: {id: 1, title: "A"}}, {book: {id: 2, title: "B"}}, {book: {id: 3}}]
        ],
        ["query Describe($title: String!) { describe(book: {id: 1, title: $title}) }", [{title: "A"}, {title: "B"}]]
    ];
}

@test:Config {
    groups: ["document_cache"]
}
isolated function testCachedDocumentsAfterPreparedOperationsAreCleared() returns error? {
    // The service caches 10 documents, so 45 operations clear its prepared operations. The second round repeats them.
    foreach int round in 0 ..< 2 {
        foreach int i in 0 ..< 45 {
            string document = string `query Book${i}($id: Int!) { book(id: $id) { id } }`;
            int id = i + round * 100;
            json actualPayload = check common:getJsonPayloadFromService(DOCUMENT_CACHE_URL, document, {id});
            test:assertEquals(actualPayload, {data: {book: {id}}}, string `Operation Book${i}, round ${round}`);
        }
    }
}
