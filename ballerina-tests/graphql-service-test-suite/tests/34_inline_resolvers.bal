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
    groups: ["inline_resolvers"]
}
isolated function testInlineResolversKeepSelectionOrder() returns error? {
    string url = "http://localhost:9091/inline_resolvers";
    string document = "{ books { pages id title day tags __typename } }";
    json actualPayload = check common:getJsonPayloadFromService(url, document);
    json expectedPayload = {
        data: {
            books: [
                {pages: 100, id: 1, title: "Dune", day: "MONDAY", tags: ["fiction", "classic"], __typename: "InlineBook"},
                {pages: 200, id: 2, title: "Emma", day: "MONDAY", tags: ["fiction", "classic"], __typename: "InlineBook"}
            ]
        }
    };
    common:assertJsonValuesWithOrder(actualPayload, expectedPayload);
}

@test:Config {
    groups: ["inline_resolvers"]
}
isolated function testInlineResolverReturningObject() returns error? {
    string url = "http://localhost:9091/inline_resolvers";
    string document = "{ book { title author { id name } } }";
    json actualPayload = check common:getJsonPayloadFromService(url, document);
    json expectedPayload = {
        data: {
            book: {title: "Dune", author: {id: 1, name: "Author 1"}}
        }
    };
    common:assertJsonValuesWithOrder(actualPayload, expectedPayload);
}

@test:Config {
    groups: ["inline_resolvers"]
}
isolated function testInlineResolverReturningError() returns error? {
    string url = "http://localhost:9091/inline_resolvers";
    string document = "{ books { id price } }";
    json actualPayload = check common:getJsonPayloadFromService(url, document);
    json expectedPayload = {
        errors: [
            {
                message: "Price is not available",
                locations: [{line: 1, column: 14}],
                path: ["books", 0, "price"]
            },
            {
                message: "Price is not available",
                locations: [{line: 1, column: 14}],
                path: ["books", 1, "price"]
            }
        ],
        data: {
            books: [{id: 1, price: null}, {id: 2, price: null}]
        }
    };
    common:assertJsonValuesWithOrder(actualPayload, expectedPayload);
}

@test:Config {
    groups: ["inline_resolvers"]
}
isolated function testInlineResolverWithArguments() returns error? {
    string url = "http://localhost:9091/inline_resolvers";
    string document = "{ book { excerpt(length: 2) } }";
    json actualPayload = check common:getJsonPayloadFromService(url, document);
    json expectedPayload = {
        data: {
            book: {excerpt: "Du"}
        }
    };
    common:assertJsonValuesWithOrder(actualPayload, expectedPayload);
}

@test:Config {
    groups: ["inline_resolvers"]
}
isolated function testInlineResolversWithAliasesAndFragments() returns error? {
    string url = "http://localhost:9091/inline_resolvers";
    string document = "{ book { name: title ...BookFields ... on InlineBook { pages } } } " +
        "fragment BookFields on InlineBook { key: id author { name } }";
    json actualPayload = check common:getJsonPayloadFromService(url, document);
    json expectedPayload = {
        data: {
            book: {name: "Dune", key: 1, author: {name: "Author 1"}, pages: 100}
        }
    };
    common:assertJsonValuesWithOrder(actualPayload, expectedPayload);
}

@test:Config {
    groups: ["inline_resolvers"]
}
isolated function testInlineResolverDoesNotDelaySiblings() returns error? {
    string url = "http://localhost:9091/inline_resolvers";
    string document = "{ orderBook { probe { siblingStarted } sibling } }";
    json actualPayload = check common:getJsonPayloadFromService(url, document);
    json expectedPayload = {
        data: {
            orderBook: {probe: {siblingStarted: true}, sibling: "started"}
        }
    };
    common:assertJsonValuesWithOrder(actualPayload, expectedPayload);
}

@test:Config {
    groups: ["inline_resolvers"]
}
isolated function testInlineResolversWithPrefetchMethods() returns error? {
    string url = "http://localhost:9091/inline_resolvers";
    string document = "{ prefetchBook { title subtitle } }";
    json actualPayload = check common:getJsonPayloadFromService(url, document);
    json expectedPayload = {
        data: {
            prefetchBook: {title: "Dune", subtitle: "A novel"}
        }
    };
    common:assertJsonValuesWithOrder(actualPayload, expectedPayload);
}

@test:Config {
    groups: ["inline_resolvers"]
}
isolated function testInlineResolversWithInterceptor() returns error? {
    string url = "http://localhost:9091/inline_resolvers_with_interceptor";
    string document = "{ book { id title author { name } } }";
    json actualPayload = check common:getJsonPayloadFromService(url, document);
    json expectedPayload = {
        data: {
            book: {id: 1, title: "Dune!", author: {name: "Author 1!"}}
        }
    };
    common:assertJsonValuesWithOrder(actualPayload, expectedPayload);
}

@test:Config {
    groups: ["inline_resolvers"]
}
isolated function testInlineResolversWithCache() returns error? {
    string url = "http://localhost:9091/inline_resolvers_with_cache";
    string document = "{ book { id title author { name } } }";
    json expectedPayload = {
        data: {
            book: {id: 1, title: "Dune", author: {name: "Author 1"}}
        }
    };
    foreach int i in 0 ..< 2 {
        json actualPayload = check common:getJsonPayloadFromService(url, document);
        common:assertJsonValuesWithOrder(actualPayload, expectedPayload);
    }
}

@test:Config {
    groups: ["inline_resolvers"]
}
isolated function testInlineIgnoredWhereNotApplicable() returns error? {
    string url = "http://localhost:9091/inline_resolvers";
    string document = "{ greeting hierarchicalBook { details { title } } nonIsolatedBook { title } }";
    json actualPayload = check common:getJsonPayloadFromService(url, document);
    json expectedPayload = {
        data: {
            greeting: "Hello",
            hierarchicalBook: {details: {title: "Dune"}},
            nonIsolatedBook: {title: "Emma"}
        }
    };
    common:assertJsonValuesWithOrder(actualPayload, expectedPayload);
}

@test:Config {
    groups: ["inline_resolvers"]
}
isolated function testInlineResolversKeepFieldCacheEntriesApart() returns error? {
    string url = "http://localhost:9091/inline_resolvers_with_field_cache";
    lock {
        inlineCacheHolderKind = 1;
    }
    json actualPayload = check common:getJsonPayloadFromService(url,
        "{ holder { ... on InlineCacheT1 { a(x: 5) { b { c } } } } }");
    common:assertJsonValuesWithOrder(actualPayload, {data: {holder: {a: {b: {c: "T1"}}}}});
    lock {
        inlineCacheHolderKind = 2;
    }
    actualPayload = check common:getJsonPayloadFromService(url,
        "{ holder { ... on InlineCacheT2 { a { b(x: 5) { c } } } } }");
    common:assertJsonValuesWithOrder(actualPayload, {data: {holder: {a: {b: {c: "T2"}}}}});
}

