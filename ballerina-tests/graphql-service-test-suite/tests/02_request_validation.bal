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

import ballerina/graphql_test_common as common;
import ballerina/http;
import ballerina/test;
import ballerina/url;

@test:Config {
    groups: ["request_validation", "listener"]
}
isolated function testMultipleOperationsWithoutOperationNameInRequest() returns error? {
    string document = check common:getGraphqlDocumentFromFile("multiple_operations_without_operation_name_in_request");
    string url = "http://localhost:9091/records";
    json actualPayload = check common:getJsonPayloadFromService(url, document);
    json expectedPayload = {
        errors: [
            {
                message: "Must provide operation name if query contains multiple operations.",
                locations: []
            }
        ]
    };
    common:assertJsonValuesWithOrder(actualPayload, expectedPayload);
}

@test:Config {
    groups: ["request_validation", "listener"]
}
isolated function testMultipleOperationsWithInvalidOperationInRequest() returns error? {
    string document = check common:getGraphqlDocumentFromFile("multiple_operations_without_operation_name_in_request");
    string url = "http://localhost:9091/records";
    json actualPayload = check common:getJsonPayloadFromService(url, document, operationName = "invalid");
    json expectedPayload = {
        errors: [
            {
                message: "Unknown operation named \"invalid\".",
                locations: []
            }
        ]
    };
    common:assertJsonValuesWithOrder(actualPayload, expectedPayload);
}

@test:Config {
    groups: ["request_validation", "listener"]
}
isolated function testInvalidGetRequestWithoutQuery() returns error? {
    http:Client httpClient = check new ("http://localhost:9091", httpVersion = "1.1");
    http:Response response = check httpClient->get("/records");
    common:assertResponseForBadRequest(response);
    test:assertEquals(response.getTextPayload(), "Query not found");
}

@test:Config {
    groups: ["request_validation", "listener"]
}
isolated function testGetRequest() returns error? {
    string document = "query getDetective{ detective { name }}";
    string encodedDocument = check url:encode(document, "UTF-8");
    json expectedPayload = {
        data: {
            detective: {
                name: "Sherlock Holmes"
            }
        }
    };
    http:Client httpClient = check new ("http://localhost:9091", httpVersion = "1.1");
    string path = "/records?query=" + encodedDocument;
    json actualPayload = check httpClient->get(path);
    common:assertJsonValuesWithOrder(actualPayload, expectedPayload);
}

@test:Config {
    groups: ["request_validation", "listener"]
}
isolated function testGetRequestWithVariables() returns error? {
    string document = "query getProfile($profileId: Int!) { profile(id: $profileId) { name } }";
    string encodedDocument = check url:encode(document, "UTF-8");
    string encodedVariables = check url:encode({profileId: 1}.toJsonString(), "UTF-8");
    json expectedPayload = {
        data: {
            profile: {
                name: "Walter White"
            }
        }
    };
    http:Client httpClient = check new ("http://localhost:9091", httpVersion = "1.1");
    string path = string `/records?query=${encodedDocument}&variables=${encodedVariables}`;
    json actualPayload = check httpClient->get(path);
    common:assertJsonValuesWithOrder(actualPayload, expectedPayload);
}

@test:Config {
    groups: ["request_validation", "listener"],
    dataProvider: dataProviderGetRequestWithInvalidVariables
}
isolated function testGetRequestWithInvalidVariables(string variables) returns error? {
    string document = "query getProfile($profileId: Int!) { profile(id: $profileId) { name } }";
    string encodedDocument = check url:encode(document, "UTF-8");
    string encodedVariables = check url:encode(variables, "UTF-8");
    http:Client httpClient = check new ("http://localhost:9091", httpVersion = "1.1");
    string path = string `/records?query=${encodedDocument}&variables=${encodedVariables}`;
    http:Response response = check httpClient->get(path);
    common:assertResponseForBadRequest(response);
    test:assertEquals(response.getTextPayload(), "Invalid format in request parameter: variables");
}

function dataProviderGetRequestWithInvalidVariables() returns string[][] {
    return [
        ["\"Walter White\""],
        ["{\"profileId\": 1"]
    ];
}

@test:Config {
    groups: ["request_validation", "listener"]
}
isolated function testGetRequestWithEmptyQuery() returns error? {
    http:Client httpClient = check new ("http://localhost:9091", httpVersion = "1.1");
    string path = "/records?query=";
    http:Response response = check httpClient->get(path);
    common:assertResponseForBadRequest(response);
    test:assertEquals(response.getTextPayload(), "Query not found");
}

@test:Config {
    groups: ["request_validation", "listener"]
}
isolated function testInvalidJsonPayload() returns error? {
    http:Request request = new;
    request.setJsonPayload({});
    string payload = check common:getTextPayloadFromBadRequest("http://localhost:9091/records", request);
    test:assertEquals(payload, "Invalid request body");
}

@test:Config {
    groups: ["request_validation", "listener"]
}
isolated function testEmptyStringAsQuery() returns error? {
    http:Request request = new;
    request.setJsonPayload({query: ""});
    string payload = check common:getTextPayloadFromBadRequest("http://localhost:9091/records", request);
    test:assertEquals(payload, "Invalid request body");
}

@test:Config {
    groups: ["request_validation", "listener"]
}
isolated function testInvalidContentType() returns error? {
    http:Request request = new;
    request.setPayload("invalid");
    string payload = check common:getTextPayloadFromBadRequest("http://localhost:9091/records", request);
    test:assertEquals(payload, "Invalid 'Content-type' received");
}

@test:Config {
    groups: ["request_validation", "listener"]
}
isolated function testContentTypeGraphql() returns error? {
    http:Request request = new;
    request.setHeader("Content-Type", "application/graphql");
    string payload = check common:getTextPayloadFromBadRequest("http://localhost:9091/records", request);
    test:assertEquals(payload, "Content-Type 'application/graphql' is not yet supported");
}

@test:Config {
    groups: ["request_validation", "listener"]
}
isolated function testInvalidRequestBody() returns error? {
    http:Request request = new;
    request.setTextPayload("Invalid");
    request.setHeader("Content-Type", "application/json");
    string payload = check common:getTextPayloadFromBadRequest("http://localhost:9091/records", request);
    test:assertEquals(payload, "Invalid request body");
}


@test:Config {
    groups: ["request_validation", "listener"],
    dataProvider: dataProviderNonQueryOperationsOverGet
}
isolated function testNonQueryOperationOverGetRequest(string url, string document, string? operationName,
        string kind, int column) returns error? {
    http:Client httpClient = check new (url, httpVersion = "1.1");
    string path = "?query=" + check url:encode(document, "UTF-8");
    if operationName is string {
        path += "&operationName=" + operationName;
    }
    http:Response response = check httpClient->get(path);
    test:assertEquals(response.statusCode, http:STATUS_METHOD_NOT_ALLOWED);
    test:assertEquals(check response.getHeader("Allow"), "POST");
    string message = string `The ${kind} operations are not allowed over the HTTP GET method. `
        + "Use the HTTP POST method instead.";
    json expectedPayload = {errors: [{message, locations: [{line: 1, column}]}]};
    common:assertJsonValuesWithOrder(check response.getJsonPayload(), expectedPayload);

    // The operation must not be executed
    http:Client countClient = check new ("http://localhost:9091", httpVersion = "1.1");
    json actualPayload = check countClient->get("/http_methods?query=" + check url:encode("{ count }", "UTF-8"));
    common:assertJsonValuesWithOrder(actualPayload, {data: {count: 0}});
}

isolated function dataProviderNonQueryOperationsOverGet() returns map<[string, string, string?, string, int]> {
    string url1 = "http://localhost:9091/http_methods";
    string url2 = "http://localhost:9090/deprecation";
    return {
        "mutation": [url1, "mutation { increment }", (), "mutation", 1],
        "named mutation": [url1, "mutation Increment { increment }", (), "mutation", 1],
        "selected mutation": [
            url1,
            "query Count { count } mutation Increment { increment }",
            "Increment",
            "mutation",
            23
        ],
        "subscription": [url2, "subscription { instruments }", (), "subscription", 1]
    };
}

@test:Config {
    groups: ["request_validation", "listener"]
}
isolated function testSelectedQueryOperationOverGetRequest() returns error? {
    string document = "query Count { count } mutation Increment { increment }";
    http:Client httpClient = check new ("http://localhost:9091", httpVersion = "1.1");
    string path = "/http_methods?query=" + check url:encode(document, "UTF-8") + "&operationName=Count";
    json actualPayload = check httpClient->get(path);
    common:assertJsonValuesWithOrder(actualPayload, {data: {count: 0}});
}

@test:Config {
    groups: ["request_validation", "listener"]
}
isolated function testInvalidMutationOverGetRequest() returns error? {
    http:Client httpClient = check new ("http://localhost:9091", httpVersion = "1.1");
    string path = "/http_methods?query=" + check url:encode("mutation { invalid }", "UTF-8");
    http:Response response = check httpClient->get(path);
    common:assertResponseForBadRequest(response);
}
