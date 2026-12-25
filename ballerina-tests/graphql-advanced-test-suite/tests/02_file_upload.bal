// Copyright (c) 2021, WSO2 Inc. (http://www.wso2.org) All Rights Reserved.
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
import ballerina/io;
import ballerina/mime;
import ballerina/test;

@test:Config {
    groups: ["file_upload"]
}

function testSingleFileUpload() returns error? {
    string document = string `mutation($file: Upload!){ singleFileUpload(file: $file) { fileName, mimeType, content } }`;
    json variables = {"file": null};

    json operation = {
        "query": document,
        "variables": variables
    };

    json pathMap = {"0": ["variables.file"]};

    mime:Entity operations = new;
    mime:ContentDisposition contentDisposition1 = new;
    contentDisposition1.name = "operations";
    contentDisposition1.disposition = "form-data";
    operations.setContentDisposition(contentDisposition1);
    operations.setJson(operation);

    mime:Entity path = new;
    mime:ContentDisposition contentDisposition2 = new;
    contentDisposition2.name = "map";
    contentDisposition2.disposition = "form-data";
    path.setContentDisposition(contentDisposition2);
    path.setJson(pathMap);

    mime:Entity jsonFilePart = new;
    jsonFilePart.setHeader("Content-Encoding", "gzip");
    mime:ContentDisposition contentDisposition3 = new;
    contentDisposition3.name = "0";
    contentDisposition3.disposition = "form-data";
    contentDisposition3.fileName = "sample1.json";
    jsonFilePart.setContentDisposition(contentDisposition3);
    jsonFilePart.setFileAsEntityBody("./tests/resources/files/sample1.json", contentType = mime:APPLICATION_JSON);

    mime:Entity[] bodyParts = [operations, path, jsonFilePart];
    http:Request request = new;
    request.setBodyParts(bodyParts, contentType = mime:MULTIPART_FORM_DATA);

    http:Client httpClient = check new ("http://localhost:9090", httpVersion = "1.1");
    json actualPayload = check httpClient->post("/fileUpload", request);
    json receivedFileContent = check actualPayload.data.singleFileUpload.content;
    stream<io:Block, io:Error?> fileReadBlocksAsStream = check io:fileReadBlocksAsStream("./tests/resources/files/sample1.json");
    string contentFromSource = check common:getContentFromByteStream(fileReadBlocksAsStream);
    common:assertJsonValuesWithOrder(receivedFileContent, contentFromSource);
}

@test:Config {
    groups: ["file_upload"]
}
function testMultipleFileUpload() returns error? {
    string document = string `mutation($fileList: [Upload!]!){ multipleFileUpload(files: $fileList) { fileName, content } }`;
    json variables = {"fileList": [null, null, null]};

    json operation = {
        "query": document,
        "variables": variables
    };

    json pathMap = {
        "0": ["variables.fileList.0"],
        "1": ["variables.fileList.1"],
        "2": ["variables.fileList.2"]
    };

    mime:Entity operations = new;
    mime:ContentDisposition contentDisposition1 = new;
    contentDisposition1.name = "operations";
    contentDisposition1.disposition = "form-data";
    operations.setContentDisposition(contentDisposition1);
    operations.setJson(operation);

    mime:Entity path = new;
    mime:ContentDisposition contentDisposition2 = new;
    contentDisposition2.name = "map";
    contentDisposition2.disposition = "form-data";
    path.setContentDisposition(contentDisposition2);
    path.setJson(pathMap);

    mime:Entity jsonFilePart = new;
    mime:ContentDisposition contentDisposition3 = new;
    contentDisposition3.name = "0";
    contentDisposition3.disposition = "form-data";
    contentDisposition3.fileName = "sample1.json";
    jsonFilePart.setContentDisposition(contentDisposition3);
    jsonFilePart.setFileAsEntityBody("./tests/resources/files/sample1.json", contentType = mime:APPLICATION_JSON);

    mime:Entity txtFilePart = new;
    mime:ContentDisposition contentDisposition4 = new;
    contentDisposition4.name = "1";
    contentDisposition4.disposition = "form-data";
    contentDisposition4.fileName = "sample2.txt";
    txtFilePart.setContentDisposition(contentDisposition4);
    txtFilePart.setFileAsEntityBody("./tests/resources/files/sample2.txt", contentType = mime:TEXT_PLAIN);

    mime:Entity xmlFilePart = new;
    mime:ContentDisposition contentDisposition5 = new;
    contentDisposition5.name = "2";
    contentDisposition5.disposition = "form-data";
    contentDisposition5.fileName = "sample3.xml";
    xmlFilePart.setContentDisposition(contentDisposition5);
    xmlFilePart.setFileAsEntityBody("./tests/resources/files/sample3.xml", contentType = mime:APPLICATION_XML);

    mime:Entity[] bodyParts = [operations, path, jsonFilePart, txtFilePart, xmlFilePart];
    http:Request request = new;
    request.setBodyParts(bodyParts, contentType = mime:MULTIPART_FORM_DATA);

    http:Client httpClient = check new ("http://localhost:9090", httpVersion = "1.1");
    json actualPayload = check httpClient->post("/fileUpload", request);

    json recevedContents = check actualPayload.data.multipleFileUpload;
    json receivedJsonFileContent = check (<json[]>recevedContents)[0].content;
    stream<io:Block, io:Error?> fileReadBlocksAsStream = check io:fileReadBlocksAsStream("./tests/resources/files/sample1.json");
    string jsonContentFromSource = check common:getContentFromByteStream(fileReadBlocksAsStream);
    common:assertJsonValuesWithOrder(receivedJsonFileContent, jsonContentFromSource);

    json receivedTxtFileContent = check (<json[]>recevedContents)[1].content;
    fileReadBlocksAsStream = check io:fileReadBlocksAsStream("./tests/resources/files/sample2.txt");
    string txtContentFromSource = check common:getContentFromByteStream(fileReadBlocksAsStream);
    common:assertJsonValuesWithOrder(receivedTxtFileContent, txtContentFromSource);

    json receivedXmlFileContent = check (<json[]>recevedContents)[2].content;
    fileReadBlocksAsStream = check io:fileReadBlocksAsStream("./tests/resources/files/sample3.xml");
    string xmlContentFromSource = check common:getContentFromByteStream(fileReadBlocksAsStream);
    common:assertJsonValuesWithOrder(receivedXmlFileContent, xmlContentFromSource);
}

@test:Config {
    groups: ["file_upload"]
}
isolated function testUndefinedVariableWithMultipartRequest1() returns error? {
    string document = string `mutation($files: [Upload!]!){ multipleFileUpload(files: $files) { fileName }}`;
    json variables = {"files": [null]};

    json operation = {
        "query": document,
        "variables": variables
    };

    json pathMap = {
        "0": ["variables.files.1"]
    };

    mime:Entity operations = new;
    mime:ContentDisposition contentDisposition1 = new;
    contentDisposition1.name = "operations";
    contentDisposition1.disposition = "form-data";
    operations.setContentDisposition(contentDisposition1);
    operations.setJson(operation);

    mime:Entity path = new;
    mime:ContentDisposition contentDisposition2 = new;
    contentDisposition2.name = "map";
    contentDisposition2.disposition = "form-data";
    path.setContentDisposition(contentDisposition2);
    path.setJson(pathMap);

    mime:Entity jsonFilePart = new;
    mime:ContentDisposition contentDisposition3 = new;
    contentDisposition3.name = "0";
    contentDisposition3.disposition = "form-data";
    contentDisposition3.fileName = "sample1.json";
    jsonFilePart.setContentDisposition(contentDisposition3);
    jsonFilePart.setFileAsEntityBody("./tests/resources/files/sample1.json", contentType = mime:APPLICATION_JSON);

    mime:Entity[] bodyParts = [operations, path, jsonFilePart];
    http:Request request = new;
    request.setBodyParts(bodyParts, contentType = mime:MULTIPART_FORM_DATA);

    http:Client httpClient = check new ("http://localhost:9090", httpVersion = "1.1");
    http:Response response = check httpClient->post("/fileUpload", request);
    int statusCode = response.statusCode;
    test:assertEquals(statusCode, 400);
    string actualPaylaod = check response.getTextPayload();
    string expectedMessage = "Undefined variable found in multipart request `map`";
    test:assertEquals(actualPaylaod, expectedMessage);
}

@test:Config {
    groups: ["file_upload"]
}
isolated function testUndefinedVariableWithMultipartRequest2() returns error? {
    string document = string `mutation($files: [Upload!]!){ multipleFileUpload(files: $files) { fileName }}`;
    json variables = {"files": [null]};

    json operation = {
        "query": document,
        "variables": variables
    };

    json pathMap = {
        "0": ["files.1"]
    };

    mime:Entity operations = new;
    mime:ContentDisposition contentDisposition1 = new;
    contentDisposition1.name = "operations";
    contentDisposition1.disposition = "form-data";
    operations.setContentDisposition(contentDisposition1);
    operations.setJson(operation);

    mime:Entity path = new;
    mime:ContentDisposition contentDisposition2 = new;
    contentDisposition2.name = "map";
    contentDisposition2.disposition = "form-data";
    path.setContentDisposition(contentDisposition2);
    path.setJson(pathMap);

    mime:Entity jsonFilePart = new;
    mime:ContentDisposition contentDisposition3 = new;
    contentDisposition3.name = "0";
    contentDisposition3.disposition = "form-data";
    contentDisposition3.fileName = "sample1.json";
    jsonFilePart.setContentDisposition(contentDisposition3);
    jsonFilePart.setFileAsEntityBody("./tests/resources/files/sample1.json", contentType = mime:APPLICATION_JSON);

    mime:Entity[] bodyParts = [operations, path, jsonFilePart];
    http:Request request = new;
    request.setBodyParts(bodyParts, contentType = mime:MULTIPART_FORM_DATA);

    http:Client httpClient = check new ("http://localhost:9090", httpVersion = "1.1");
    http:Response response = check httpClient->post("/fileUpload", request);
    int statusCode = response.statusCode;
    test:assertEquals(statusCode, 400);
    string actualPaylaod = check response.getTextPayload();
    string expectedMessage = "Undefined variable found in multipart request `map`";
    test:assertEquals(actualPaylaod, expectedMessage);
}

@test:Config {
    groups: ["file_upload"]
}
isolated function testMissingContentInMultipartRequest() returns error? {
    string document = string `mutation($files: [Upload!]!){ multipleFileUpload(files: $files) }`;
    json variables = {"files": [null, null]};

    json operation = {
        "query": document,
        "variables": variables
    };

    json pathMap = {
        "0": ["variables.files.0"]
    };

    mime:Entity operations = new;
    mime:ContentDisposition contentDisposition1 = new;
    contentDisposition1.name = "operations";
    contentDisposition1.disposition = "form-data";
    operations.setContentDisposition(contentDisposition1);
    operations.setJson(operation);

    mime:Entity path = new;
    mime:ContentDisposition contentDisposition2 = new;
    contentDisposition2.name = "map";
    contentDisposition2.disposition = "form-data";
    path.setContentDisposition(contentDisposition2);
    path.setJson(pathMap);

    mime:Entity jsonFilePart = new;
    mime:ContentDisposition contentDisposition3 = new;
    contentDisposition3.name = "0";
    contentDisposition3.disposition = "form-data";
    contentDisposition3.fileName = "sample1.json";
    jsonFilePart.setContentDisposition(contentDisposition3);
    jsonFilePart.setFileAsEntityBody("./tests/resources/files/sample1.json", contentType = mime:APPLICATION_JSON);

    mime:Entity[] bodyParts = [operations, path, jsonFilePart];
    http:Request request = new;
    request.setBodyParts(bodyParts, contentType = mime:MULTIPART_FORM_DATA);

    http:Client httpClient = check new ("http://localhost:9090", httpVersion = "1.1");
    http:Response response = check httpClient->post("/fileUpload", request);
    int statusCode = response.statusCode;
    test:assertEquals(statusCode, 400);
    string actualPaylaod = check response.getTextPayload();
    string expectedMessage = "File content is missing in multipart request";
    test:assertEquals(actualPaylaod, expectedMessage);
}

@test:Config {
    groups: ["file_upload"]
}
isolated function testInvalidMapFieldInMultipartRequest() returns error? {
    string document = string `mutation($files: [Upload!]!){ multipleFileUpload(files: $files) }`;
    json variables = {"files": [null]};

    json operation = {
        "query": document,
        "variables": variables
    };

    json pathMap = {
        "0": "variables.files.0"
    };

    mime:Entity operations = new;
    mime:ContentDisposition contentDisposition1 = new;
    contentDisposition1.name = "operations";
    contentDisposition1.disposition = "form-data";
    operations.setContentDisposition(contentDisposition1);
    operations.setJson(operation);

    mime:Entity path = new;
    mime:ContentDisposition contentDisposition2 = new;
    contentDisposition2.name = "map";
    contentDisposition2.disposition = "form-data";
    path.setContentDisposition(contentDisposition2);
    path.setJson(pathMap);

    mime:Entity jsonFilePart = new;
    mime:ContentDisposition contentDisposition3 = new;
    contentDisposition3.name = "0";
    contentDisposition3.disposition = "form-data";
    contentDisposition3.fileName = "sample1.json";
    jsonFilePart.setContentDisposition(contentDisposition3);
    jsonFilePart.setFileAsEntityBody("./tests/resources/files/sample1.json", contentType = mime:APPLICATION_JSON);

    mime:Entity[] bodyParts = [operations, path, jsonFilePart];
    http:Request request = new;
    request.setBodyParts(bodyParts, contentType = mime:MULTIPART_FORM_DATA);

    http:Client httpClient = check new ("http://localhost:9090", httpVersion = "1.1");
    http:Response response = check httpClient->post("/fileUpload", request);
    int statusCode = response.statusCode;
    test:assertEquals(statusCode, 400);
    string actualPaylaod = check response.getTextPayload();
    string expectedMessage = "Invalid type for multipart request field ‘map’ value";
    test:assertEquals(actualPaylaod, expectedMessage);
}

@test:Config {
    groups: ["file_upload"]
}
isolated function testInvalidMapTypeInMultipartRequest() returns error? {
    string document = string `mutation($files: [Upload!]!){ multipleFileUpload(files: $files) }`;
    json variables = {"files": [null]};

    json operation = {
        "query": document,
        "variables": variables
    };

    json pathMap = {
        "0": [2]
    };

    mime:Entity operations = new;
    mime:ContentDisposition contentDisposition1 = new;
    contentDisposition1.name = "operations";
    contentDisposition1.disposition = "form-data";
    operations.setContentDisposition(contentDisposition1);
    operations.setJson(operation);

    mime:Entity path = new;
    mime:ContentDisposition contentDisposition2 = new;
    contentDisposition2.name = "map";
    contentDisposition2.disposition = "form-data";
    path.setContentDisposition(contentDisposition2);
    path.setJson(pathMap);

    mime:Entity jsonFilePart = new;
    mime:ContentDisposition contentDisposition3 = new;
    contentDisposition3.name = "0";
    contentDisposition3.disposition = "form-data";
    contentDisposition3.fileName = "sample1.json";
    jsonFilePart.setContentDisposition(contentDisposition3);
    jsonFilePart.setFileAsEntityBody("./tests/resources/files/sample1.json", contentType = mime:APPLICATION_JSON);

    mime:Entity[] bodyParts = [operations, path, jsonFilePart];
    http:Request request = new;
    request.setBodyParts(bodyParts, contentType = mime:MULTIPART_FORM_DATA);

    http:Client httpClient = check new ("http://localhost:9090", httpVersion = "1.1");
    http:Response response = check httpClient->post("/fileUpload", request);
    int statusCode = response.statusCode;
    test:assertEquals(statusCode, 400);
    string actualPaylaod = check response.getTextPayload();
    string expectedMessage = "Invalid file path value found in multipart request ‘map’";
    test:assertEquals(actualPaylaod, expectedMessage);
}

@test:Config {
    groups: ["file_upload"]
}

function testNonNullVariableValueWithMutipartRequest() returns error? {
    string document = string `mutation($file: Upload!){ singleFileUpload(file: $file) { fileName, mimeType, content } }`;
    json variables = {"file": "file"};

    json operation = {
        "query": document,
        "variables": variables
    };

    json pathMap = {"0": ["variables.file"]};

    mime:Entity operations = new;
    mime:ContentDisposition contentDisposition1 = new;
    contentDisposition1.name = "operations";
    contentDisposition1.disposition = "form-data";
    operations.setContentDisposition(contentDisposition1);
    operations.setJson(operation);

    mime:Entity path = new;
    mime:ContentDisposition contentDisposition2 = new;
    contentDisposition2.name = "map";
    contentDisposition2.disposition = "form-data";
    path.setContentDisposition(contentDisposition2);
    path.setJson(pathMap);

    mime:Entity jsonFilePart = new;
    jsonFilePart.setHeader("Content-Encoding", "gzip");
    mime:ContentDisposition contentDisposition3 = new;
    contentDisposition3.name = "0";
    contentDisposition3.disposition = "form-data";
    contentDisposition3.fileName = "sample1.json";
    jsonFilePart.setContentDisposition(contentDisposition3);
    jsonFilePart.setFileAsEntityBody("./tests/resources/files/sample1.json", contentType = mime:APPLICATION_JSON);

    mime:Entity[] bodyParts = [operations, path, jsonFilePart];
    http:Request request = new;
    request.setBodyParts(bodyParts, contentType = mime:MULTIPART_FORM_DATA);

    http:Client httpClient = check new ("http://localhost:9090", httpVersion = "1.1");
    http:Response response = check httpClient->post("/fileUpload", request);
    int statusCode = response.statusCode;
    test:assertEquals(statusCode, 400);
    string actualPaylaod = check response.getTextPayload();
    string expectedMessage = "Variable value should be `null`";
    test:assertEquals(actualPaylaod, expectedMessage);
}

@test:Config {
    groups: ["file_upload"]
}
function testFileUploadWithOtherVariables() returns error? {
    string document = string `mutation($file: Upload!, $description: String!, $tags: [String!]) { fileUploadWithDescription(file: $file, description: $description, tags: $tags) }`;
    json variables = {"file": null, "description": "A sample file", "tags": ["json", "sample"]};
    json pathMap = {"0": ["variables.file"]};
    http:Response response = check sendMultipartRequest({"query": document, "variables": variables}, pathMap);
    test:assertEquals(response.statusCode, 200);
    json expectedPayload = {data: {fileUploadWithDescription: "sample1.json: A sample file [json, sample]"}};
    common:assertJsonValuesWithOrder(check response.getJsonPayload(), expectedPayload);
}

@test:Config {
    groups: ["file_upload"]
}
function testFileUploadWithInputObjectVariable() returns error? {
    string document = string `mutation($file: Upload!, $description: String!) { fileUploadWithDescription(file: $file, description: $description) }`;
    json variables = {"file": null, "description": "A sample file", "unused": {"key": [1, 2]}, "empty": []};
    json pathMap = {"0": ["variables.file"]};
    http:Response response = check sendMultipartRequest({"query": document, "variables": variables}, pathMap);
    test:assertEquals(response.statusCode, 200);
    json expectedPayload = {data: {fileUploadWithDescription: "sample1.json: A sample file []"}};
    common:assertJsonValuesWithOrder(check response.getJsonPayload(), expectedPayload);
}

@test:Config {
    groups: ["file_upload"]
}
function testMultipleFileUploadWithOtherListVariable() returns error? {
    string document = string `mutation($files: [Upload!]!, $tags: [String!]!) { multipleFileUploadWithTags(files: $files, tags: $tags) }`;
    json variables = {"files": [null], "tags": ["first"]};
    json pathMap = {"0": ["variables.files.0"]};
    http:Response response = check sendMultipartRequest({"query": document, "variables": variables}, pathMap);
    test:assertEquals(response.statusCode, 200);
    json expectedPayload = {data: {multipleFileUploadWithTags: ["sample1.json: first"]}};
    common:assertJsonValuesWithOrder(check response.getJsonPayload(), expectedPayload);
}

@test:Config {
    groups: ["file_upload"]
}
function testNegativeListIndexInMultipartRequest() returns error? {
    string document = string `mutation($files: [Upload!]!){ multipleFileUpload(files: $files) { fileName } }`;
    json variables = {"files": [null]};
    json pathMap = {"0": ["variables.files.-1"]};
    http:Response response = check sendMultipartRequest({"query": document, "variables": variables}, pathMap);
    test:assertEquals(response.statusCode, 400);
    test:assertEquals(check response.getTextPayload(), "Undefined variable found in multipart request `map`");
}

@test:Config {
    groups: ["file_upload"]
}
function testNonFileValueInFileListOfMultipartRequest() returns error? {
    string document = string `mutation($files: [Upload!]!){ multipleFileUpload(files: $files) { fileName } }`;
    json variables = {"files": [null, "not a file"]};
    json pathMap = {"0": ["variables.files.0"]};
    http:Response response = check sendMultipartRequest({"query": document, "variables": variables}, pathMap);
    test:assertEquals(response.statusCode, 400);
    test:assertEquals(check response.getTextPayload(), "File content is missing in multipart request");
}

@test:Config {
    groups: ["file_upload"],
    dependsOn: [
        testFileUploadWithOtherVariables, testFileUploadWithInputObjectVariable,
        testMultipleFileUploadWithOtherListVariable, testNegativeListIndexInMultipartRequest,
        testNonFileValueInFileListOfMultipartRequest
    ]
}
function testQueryAfterMultipartRequests() returns error? {
    http:Client httpClient = check new ("http://localhost:9090", httpVersion = "1.1");
    json actualPayload = check httpClient->post("/fileUpload", {query: "{ name }"});
    common:assertJsonValuesWithOrder(actualPayload, {data: {name: "/fileUpload"}});
}

@test:Config {
    groups: ["file_upload"],
    dataProvider: dataProviderMultipartRequestOrigins
}
function testMultipartRequestOrigin(string path, map<string> headers, int statusCode) returns error? {
    string document = string `mutation($file: Upload!) { fileName(file: $file) }`;
    json variables = {"file": null};
    json pathMap = {"0": ["variables.file"]};
    http:Response response = check sendMultipartRequest({"query": document, "variables": variables}, pathMap,
            path, headers);
    test:assertEquals(response.statusCode, statusCode);
    if statusCode == http:STATUS_OK {
        common:assertJsonValuesWithOrder(check response.getJsonPayload(), {data: {fileName: "sample1.json"}});
    } else {
        test:assertEquals(check response.getTextPayload(), "Multipart requests are not allowed from this origin");
    }
}

function dataProviderMultipartRequestOrigins() returns map<[string, map<string>, int]> {
    string path = "/fileUploadWithCors";
    string otherOrigin = "http://www.example.com";
    return {
        "no origin": [path, {}, 200],
        "same origin": [path, {"Origin": "http://localhost:9090", "Sec-Fetch-Site": "same-origin"}, 200],
        "user initiated": [path, {"Sec-Fetch-Site": "none"}, 200],
        "allowed origin": [path, {"Origin": "http://www.wso2.com", "Sec-Fetch-Site": "cross-site"}, 200],
        "allowed origin without fetch metadata": [path, {"Origin": "http://www.wso2.com"}, 200],
        "host as origin without fetch metadata": [path, {"Origin": "http://localhost:9090"}, 200],
        "other origin": [path, {"Origin": otherOrigin, "Sec-Fetch-Site": "cross-site"}, 403],
        "other origin on the same site": [path, {"Origin": otherOrigin, "Sec-Fetch-Site": "same-site"}, 403],
        "other origin without fetch metadata": [path, {"Origin": otherOrigin}, 403],
        "opaque origin": [path, {"Origin": "null", "Sec-Fetch-Site": "cross-site"}, 403],
        "cross site without origin": [path, {"Sec-Fetch-Site": "cross-site"}, 403]
    };
}

function sendMultipartRequest(json operation, json pathMap, string path = "/fileUpload", map<string> headers = {})
returns http:Response|error {
    mime:Entity operations = new;
    mime:ContentDisposition operationsDisposition = new;
    operationsDisposition.name = "operations";
    operationsDisposition.disposition = "form-data";
    operations.setContentDisposition(operationsDisposition);
    operations.setJson(operation);

    mime:Entity pathMapPart = new;
    mime:ContentDisposition mapDisposition = new;
    mapDisposition.name = "map";
    mapDisposition.disposition = "form-data";
    pathMapPart.setContentDisposition(mapDisposition);
    pathMapPart.setJson(pathMap);

    mime:Entity filePart = new;
    mime:ContentDisposition fileDisposition = new;
    fileDisposition.name = "0";
    fileDisposition.disposition = "form-data";
    fileDisposition.fileName = "sample1.json";
    filePart.setContentDisposition(fileDisposition);
    filePart.setFileAsEntityBody("./tests/resources/files/sample1.json", contentType = mime:APPLICATION_JSON);

    http:Request request = new;
    request.setBodyParts([operations, pathMapPart, filePart], contentType = mime:MULTIPART_FORM_DATA);
    foreach [string, string] [name, value] in headers.entries() {
        request.setHeader(name, value);
    }
    http:Client httpClient = check new ("http://localhost:9090", httpVersion = "1.1");
    return httpClient->post(path, request);
}
