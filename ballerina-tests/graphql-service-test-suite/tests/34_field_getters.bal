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

@test:Config {
    groups: ["field_getters"]
}
isolated function testFieldGettersKeepSelectionOrder() returns error? {
    string url = "http://localhost:9091/field_getters";
    string document = "{ books { pages id title subtitle day tags __typename author { name } } }";
    json actualPayload = check common:getJsonPayloadFromService(url, document);
    json expectedPayload = {
        data: {
            books: [
                {
                    pages: 100,
                    id: 1,
                    title: "Dune",
                    subtitle: null,
                    day: "MONDAY",
                    tags: ["fiction", "classic"],
                    __typename: "GetterBook",
                    author: {name: "Author 1"}
                },
                {
                    pages: 200,
                    id: 2,
                    title: "Emma",
                    subtitle: "A novel",
                    day: "MONDAY",
                    tags: ["fiction", "classic"],
                    __typename: "GetterBook",
                    author: {name: "Author 2"}
                }
            ]
        }
    };
    common:assertJsonValuesWithOrder(actualPayload, expectedPayload);
}

@test:Config {
    groups: ["field_getters"]
}
isolated function testFieldGettersWithAliasesAndFragments() returns error? {
    string url = "http://localhost:9091/field_getters";
    string document = "{ book { name: title ...BookFields ... on GetterBook { pages again: title } } } " +
        "fragment BookFields on GetterBook { key: id author { name } }";
    json actualPayload = check common:getJsonPayloadFromService(url, document);
    json expectedPayload = {
        data: {
            book: {name: "Dune", key: 1, author: {name: "Author 1"}, pages: 100, again: "Dune"}
        }
    };
    common:assertJsonValuesWithOrder(actualPayload, expectedPayload);
}

@test:Config {
    groups: ["field_getters"]
}
isolated function testFieldGettersWithInterceptor() returns error? {
    string url = "http://localhost:9091/field_getters_with_interceptor";
    string document = "{ book { id title author { name } } }";
    json actualPayload = check common:getJsonPayloadFromService(url, document);
    json expectedPayload = {
        data: {
            book: {id: 1, title: "Dune!", author: {name: "Author 1!"}}
        }
    };
    common:assertJsonValuesWithOrder(actualPayload, expectedPayload);
}
