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

import ballerina/http;
import ballerina/io;
import ballerina/jballerina.java;
import ballerina/mime;
import ballerina/websocket;

isolated function handleGetRequests(Engine engine, Context context, http:Request request) returns http:Response {
    string? query = request.getQueryParamValue(PARAM_QUERY);
    if query is string && query != "" {
        string? operationName = request.getQueryParamValue(PARAM_OPERATION_NAME);
        string? variablesString = request.getQueryParamValue(PARAM_VARIABLES);
        json|error variables = variablesString is string ? variablesString.fromJsonString() : ();
        if variables is map<json> || variables is () {
            return getResponseFromQuery(engine, query, operationName, variables, context, isGetRequest = true);
        } else {
            return createResponse("Invalid format in request parameter: variables", http:STATUS_BAD_REQUEST);
        }
    } else {
        return createResponse("Query not found", http:STATUS_BAD_REQUEST);
    }
}

isolated function handlePostRequests(Engine engine, Context context, http:Request request,
        readonly & string[] allowedOrigins = []) returns http:Response {
    string contentType = request.getContentType();
    if contentType == CONTENT_TYPE_JSON {
        return getResponseFromJsonPayload(engine, context, request);
    } else if contentType == CONTENT_TYPE_GQL {
        return createResponse("Content-Type 'application/graphql' is not yet supported", http:STATUS_BAD_REQUEST);
    } else if contentType.includes(CONTENT_TYPE_MULTIPART_FORM_DATA) {
        // A browser sends a multipart request to another origin without a CORS preflight request. Therefore, the
        // origin of the request is validated here.
        if !isFromAllowedOrigin(request, allowedOrigins) {
            return createResponse("Multipart requests are not allowed from this origin", http:STATUS_FORBIDDEN);
        }
        return getResponseFromMultipartPayload(engine, context, request);
    } else {
        return createResponse("Invalid 'Content-type' received", http:STATUS_BAD_REQUEST);
    }
}

isolated function isFromAllowedOrigin(http:Request request, readonly & string[] allowedOrigins) returns boolean {
    string|http:HeaderNotFoundError fetchSite = request.getHeader(HTTP_SEC_FETCH_SITE_HEADER);
    if fetchSite is string && (fetchSite == FETCH_SITE_SAME_ORIGIN || fetchSite == FETCH_SITE_NONE) {
        return true;
    }
    string|http:HeaderNotFoundError origin = request.getHeader(HTTP_ORIGIN_HEADER);
    if origin is http:HeaderNotFoundError {
        // The clients other than the browsers do not send the origin
        return fetchSite is http:HeaderNotFoundError;
    }
    if allowedOrigins.indexOf(ALLOW_ALL_ORIGINS) != () || allowedOrigins.indexOf(origin) != () {
        return true;
    }
    if fetchSite is string {
        return false;
    }
    // The browsers that do not send the `Sec-Fetch-Site` header: compare the origin against the host
    string|http:HeaderNotFoundError host = request.getHeader(HTTP_HOST_HEADER);
    int? schemeEnd = origin.indexOf("://");
    if host is http:HeaderNotFoundError || schemeEnd is () {
        return false;
    }
    return origin.substring(schemeEnd + 3).equalsIgnoreCaseAscii(host);
}

isolated function getResponseFromJsonPayload(Engine engine, Context context, http:Request request,
        map<Upload|Upload[]> fileInfo = {}) returns http:Response {
    json|http:ClientError payload = request.getJsonPayload();
    if payload is http:ClientError {
        return createResponse("Invalid request body", http:STATUS_BAD_REQUEST);
    }
    json|error document = payload.query;
    if document !is string || document == "" {
        return createResponse("Invalid request body", http:STATUS_BAD_REQUEST);
    }
    json|error variables = payload.variables;
    variables = variables is error ? () : variables;
    if variables is map<json> || variables is () {
        return getResponseFromQuery(engine, document, getOperationName(payload), variables, context, fileInfo);
    }
    return createResponse("Invalid format in request parameter: variables", http:STATUS_BAD_REQUEST);
}

isolated function getResponseFromQuery(Engine engine, string document, string? operationName, map<json>? variables,
        Context context, map<Upload|Upload[]> fileInfo = {}, boolean isGetRequest = false) returns http:Response {
    TraceObserverContext traceObserverContext = {
        context,
        operationName: OPERATION_VALIDATION
    };
    addTracingInfomation(traceObserverContext);
    parser:OperationNode|OutputObject validationResult = engine.validate(document, operationName, variables);
    http:Response response;
    if validationResult is OutputObject {
        response = createResponse(validationResult.toJson(), http:STATUS_BAD_REQUEST);
        stopTracing(context, error("Validation failed with error: " + validationResult.errors.toJsonString()));
    } else if isGetRequest && validationResult.getKind() != parser:OPERATION_QUERY {
        // Only the query operations can be executed using the HTTP GET method
        stopTracing(context);
        response = getMethodNotAllowedResponse(validationResult);
    } else {
        stopTracing(context);
        context.setFileInfo(fileInfo);
        traceObserverContext = {
            context,
            operationType: validationResult.getKind(),
            operationName: OPERATION_EXECUTION
        };
        addTracingInfomation(traceObserverContext);
        response = getResponseFromExecution(engine, validationResult, context);
        stopTracing(context);
    }
    stopTracing(context);
    return response;
}

isolated function getMethodNotAllowedResponse(parser:OperationNode operationNode) returns http:Response {
    string message = string `The ${operationNode.getKind()} operations are not allowed over the HTTP GET method. `
        + "Use the HTTP POST method instead.";
    ErrorDetail errorDetail = {message, locations: [operationNode.getLocation()]};
    http:Response response = createResponse({errors: [errorDetail.toJson()]}, http:STATUS_METHOD_NOT_ALLOWED);
    response.setHeader(HTTP_ALLOW_HEADER, http:POST);
    return response;
}

isolated function getResponseFromExecution(Engine engine, parser:OperationNode operationNode, Context context)
returns http:Response {
    OutputObject outputObject = engine.getResult(operationNode, context);
    return createResponse(outputObject.toJson());
}

isolated function createResponse(json payload, int? statusCode = ()) returns http:Response {
    http:Response response = new;
    if statusCode is int {
        response.statusCode = statusCode;
    }
    response.setPayload(payload);
    return response;
}

isolated function getOperationName(json payload) returns string? {
    json|error operationName = payload.operationName;
    if operationName is string {
        return operationName;
    }
    return;
}

isolated function getResponseFromMultipartPayload(Engine engine, Context context, http:Request request)
    returns http:Response {
    map<Upload> fileInfo = {};
    map<json> pathMap = {};
    map<json> variables = {};
    json payload = ();
    mime:Entity[]|http:ClientError bodyParts = request.getBodyParts();
    if bodyParts is mime:Entity[] {
        foreach mime:Entity part in bodyParts {
            mime:ContentDisposition contentDisposition = part.getContentDisposition();
            if contentDisposition.name == MULTIPART_OPERATIONS {
                json|mime:ParserError operation = part.getJson();
                if operation is json {
                    payload = operation;
                    json|error variableValues = operation.variables;
                    if variableValues is map<json> {
                        variables = variableValues;
                    } else {
                        return createResponse("Invlaid Mulitpart Request", http:STATUS_BAD_REQUEST);
                    }
                } else {
                    return createResponse(operation.message(), http:STATUS_BAD_REQUEST);
                }
            } else if contentDisposition.name == MULITPART_MAP {
                json|mime:ParserError paths = part.getJson();
                if paths is json {
                    if paths is map<json> {
                        pathMap = paths;
                    } else {
                        return createResponse("Invalid type for multipart request field ‘map’",
                                http:STATUS_BAD_REQUEST);
                    }
                } else {
                    return createResponse(paths.message(), http:STATUS_BAD_REQUEST);
                }
            } else {
                Upload|error handleFileFieldResult = handleFileField(part);
                if handleFileFieldResult is Upload {
                    fileInfo[part.getContentDisposition().name] = handleFileFieldResult;
                } else {
                    return createResponse(handleFileFieldResult.message(), http:STATUS_BAD_REQUEST);
                }
            }
        }
        if fileInfo.length() == 0 {
            return createResponse("File content is missing in multipart request", http:STATUS_BAD_REQUEST);
        }
        map<Upload|Upload[]>|http:Response fileInfoResult = getUploadValues(fileInfo, pathMap, variables);
        if fileInfoResult is map<Upload|Upload[]> {
            return forwardMultipartRequestToExecution(fileInfoResult, engine, context, payload);
        }
        return fileInfoResult;
    } else {
        return createResponse((<http:ClientError>bodyParts).message(), http:STATUS_BAD_REQUEST);
    }
}

isolated function handleFileField(mime:Entity bodyPart) returns Upload|error {
    string encoding = bodyPart.getContentType();
    string fileName = bodyPart.getContentDisposition().fileName;
    mime:MediaType mediaType = check mime:getMediaType(bodyPart.getContentType());
    string|mime:HeaderNotFoundError contentEncoding = bodyPart.getHeader(CONTENT_ENCODING);
    if contentEncoding is string {
        encoding = contentEncoding;
    }
    stream<byte[], io:Error?> byteStream = check bodyPart.getByteStream();
    return {
        fileName: fileName,
        mimeType: mediaType.getBaseType(),
        encoding: encoding,
        byteStream: byteStream
    };
}

isolated function getUploadValues(map<Upload> fileInfo, map<json> pathMap, map<json> variables)
    returns map<Upload|Upload[]>|http:Response {
    map<Upload> files = {}; //map of file path and file value
    if pathMap.length() == 0 {
        return createResponse("Missing multipart request field ‘map’", http:STATUS_BAD_REQUEST);
    }
    foreach string key in pathMap.keys() {
        json value = pathMap[key];
        if value is json[] {
            http:Response? validateResult = validateRequestPathArray(fileInfo, variables, files, value, key);
            if validateResult is http:Response {
                return validateResult;
            }
        } else {
            return createResponse("Invalid type for multipart request field ‘map’ value", http:STATUS_BAD_REQUEST);
        }
    }
    return createUploadInfoMap(files, variables);
}

isolated function validateRequestPathArray(map<Upload> fileInfo, map<json> variables, map<Upload> files,
        json[] paths, string key) returns http:Response? {
    if paths.length() == 0 {
        return createResponse("Missing file path in multipart request ‘map’", http:STATUS_BAD_REQUEST);
    }
    foreach json path in paths {
        if !fileInfo.hasKey(key) {
            return createResponse("Undefine file path found in multipart request ‘map’", http:STATUS_BAD_REQUEST);
        }
        if path is string {
            http:Response|string validateVariablePathResult = validateVariablePath(variables, path);
            if validateVariablePathResult is string {
                files[validateVariablePathResult] = <Upload>fileInfo[key];
                continue;
            }
            return validateVariablePathResult;
        }
        return createResponse("Invalid file path value found in multipart request ‘map’", http:STATUS_BAD_REQUEST);
    }
    return;
}

isolated function validateVariablePath(map<json> variables, string receivedPath) returns http:Response|string {
    //replace variable's null value with file path
    string path = receivedPath;
    if path.includes(PARAM_VARIABLES) && path.includes(".") {
        path = path.substring((<int>path.indexOf(".")) + 1);
        if path.includes(".") {
            string varName = path.substring(0, <int>path.indexOf("."));
            string indexPart = path.substring((<int>path.indexOf(".") + 1));
            int|error index = 'int:fromString(indexPart);
            if variables.hasKey(varName) && variables.get(varName) is json[] && index is int {
                json[] arrayValue = <json[]>variables.get(varName);
                if index >= 0 && index < arrayValue.length() {
                    if arrayValue[index] == null {
                        arrayValue[index] = path;
                        variables[varName] = arrayValue;
                        return path;
                    }
                    return createResponse("Variable value should be `null`", http:STATUS_BAD_REQUEST);
                }
            }
            return createResponse("Undefined variable found in multipart request `map`", http:STATUS_BAD_REQUEST);
        } else if !variables.hasKey(path) {
            return createResponse("Undefined variable found in multipart request `map`", http:STATUS_BAD_REQUEST);
        } else if variables.get(path) != null {
            return createResponse("Variable value should be `null`", http:STATUS_BAD_REQUEST);
        }
        return path;
    }
    return createResponse("Undefined variable found in multipart request `map`", http:STATUS_BAD_REQUEST);
}

isolated function createUploadInfoMap(map<Upload> files, map<json> variables)
    returns map<Upload|Upload[]>|http:Response {
    map<Upload|Upload[]> fileInfo = {};
    foreach string key in variables.keys() {
        json value = variables[key];
        if value is json[] {
            // Only the lists that have files mapped to them hold uploads. The other lists are passed to the engine
            // as they are.
            if !hasMappedFiles(files, key, value) {
                continue;
            }
            Upload[] fileArray = [];
            foreach json filePath in value {
                if filePath is string && files.hasKey(filePath) {
                    fileArray.push(files.get(filePath));
                } else {
                    return createResponse("File content is missing in multipart request", http:STATUS_BAD_REQUEST);
                }
            }
            fileInfo[key] = fileArray;
        } else if files.hasKey(key) {
            fileInfo[key] = files.get(key);
        }
    }
    return fileInfo;
}

isolated function hasMappedFiles(map<Upload> files, string variableName, json[] values) returns boolean {
    foreach int i in 0 ..< values.length() {
        // A file mapped to a list item is stored under the `<variable name>.<index>` key
        if values[i] == string `${variableName}.${i}` && files.hasKey(string `${variableName}.${i}`) {
            return true;
        }
    }
    return false;
}

isolated function forwardMultipartRequestToExecution(map<Upload|Upload[]> fileInfo, Engine engine,
        Context context, json payload) returns http:Response {
    if payload != () {
        http:Request request = new;
        request.setJsonPayload(payload);
        return getResponseFromJsonPayload(engine, context, request, fileInfo);
    } else {
        http:Response response = new;
        response.statusCode = http:STATUS_BAD_REQUEST;
        response.setPayload("Invalid type for the ‘operations’ multipart field");
        return response;
    }
}

isolated function getHttpService(Engine gqlEngine, GraphqlServiceConfig? serviceConfig) returns HttpService {
    final readonly & ListenerAuthConfig[]? authConfigurations = getListenerAuthConfig(serviceConfig).cloneReadOnly();
    final ContextInit contextInitFunction = getContextInit(serviceConfig);
    final CorsConfig corsConfig = getCorsConfig(serviceConfig);
    final readonly & string[] allowedOrigins = corsConfig.allowOrigins.cloneReadOnly();

    HttpService httpService = @http:ServiceConfig {
        cors: corsConfig
    }
    @display {
        label: "GraphQL Service",
        id: "graphql-service"
    }
    isolated service object {
        private final Engine engine = gqlEngine;
        private final readonly & ListenerAuthConfig[]? authConfig = authConfigurations;
        private final ContextInit contextInit = contextInitFunction;
        private final readonly & string[] allowedOrigins = allowedOrigins;

        isolated resource function get .(http:RequestContext requestContext,
                http:Request request) returns http:Response {
            Context|http:Response context = self.initContext(requestContext, request);
            if context is http:Response {
                return context;
            } else if context is Context {
                http:Response? authResult = authenticateService(self.authConfig, request);
                if authResult is http:Response {
                    return authResult;
                }
                return handleGetRequests(self.engine, context, request);
            } else {
                panic error("Unsupported type found for context");
            }
        }

        isolated resource function post .(http:RequestContext requestContext,
                http:Request request) returns http:Response {
            Context|http:Response context = self.initContext(requestContext, request);
            if context is http:Response {
                return context;
            } else if context is Context {
                http:Response? authResult = authenticateService(self.authConfig, request);
                if authResult is http:Response {
                    return authResult;
                }
                return handlePostRequests(self.engine, context, request, self.allowedOrigins);
            } else {
                panic error("Unsupported type found for context");
            }
        }

        isolated function initContext(http:RequestContext requestContext,
                http:Request request) returns Context|http:Response {
            Context|error context = self.contextInit(requestContext, request);
            if context is error {
                json payload = {errors: [toErrorDetail(context).toJson()]};
                http:Response response = new;
                if context is AuthnError || context is AuthzError {
                    response.statusCode = http:STATUS_BAD_REQUEST;
                } else {
                    response.statusCode = http:STATUS_INTERNAL_SERVER_ERROR;
                }
                response.setPayload(payload);
                return response;
            } else {
                context.setEngine(self.engine);
                return context;
            }
        }
    };
    return httpService;
}

isolated function getWebsocketService(Engine gqlEngine, readonly & __Schema schema,
        GraphqlServiceConfig? serviceConfig) returns UpgradeService {
    final readonly & ListenerAuthConfig[]? authConfigurations = getListenerAuthConfig(serviceConfig).cloneReadOnly();
    final ContextInit contextInitFunction = getContextInit(serviceConfig);
    final readonly & ServerKeepAliveConfig keepAliveConfig = getKeepAliveConfig(serviceConfig);
    UpgradeService websocketUpgradeService = @websocket:ServiceConfig {
        subProtocols: [GRAPHQL_TRANSPORT_WS],
        dispatcherKey: "type"
    } isolated service object {
        isolated resource function get .(http:Request request)
        returns websocket:Service|websocket:UpgradeError|http:HeaderNotFoundError {
            _ = check request.getHeader(WS_SUB_PROTOCOL);
            // The declarative auth is enforced before the `contextInit` function, so that the user code is not
            // executed for the unauthenticated upgrade requests.
            check authenticateUpgradeRequest(authConfigurations, request);
            Context context = check initContext(gqlEngine, contextInitFunction, request);
            return new WsService(gqlEngine, schema, context, keepAliveConfig);
        }
    };
    return websocketUpgradeService;
}

isolated function initContext(Engine engine, ContextInit contextInit, http:Request request)
    returns Context|websocket:UpgradeError {
    // TODO: Temporary initiate the request context here, since it is not yet added in the WebSocket upgrade service
    http:RequestContext requestContext = new;
    Context|error context = contextInit(requestContext, request);
    if context is error {
        if context is AuthnError || context is AuthzError {
            return error(context.message(), code = http:STATUS_BAD_REQUEST);
        }
        return error(context.message(), code = http:STATUS_INTERNAL_SERVER_ERROR);
    } else {
        context.setEngine(engine);
        return context;
    }
}

isolated function getGraphiqlService(GraphqlServiceConfig serviceConfig, string graphqlUrl,
        string? subscriptionUrl = ()) returns HttpService {
    final readonly & ListenerAuthConfig[]? authConfigurations = getListenerAuthConfig(serviceConfig).cloneReadOnly();
    final CorsConfig corsConfig = getCorsConfig(serviceConfig);

    HttpService graphiqlService = @http:ServiceConfig {
        cors: corsConfig
    } isolated service object {
        private final readonly & ListenerAuthConfig[]? authConfig = authConfigurations;

        isolated resource function get .() returns http:Response|http:InternalServerError {
            string|error htmlAsString = subscriptionUrl is string
                ? getHtmlContentFromResources(graphqlUrl, subscriptionUrl)
                : getHtmlContentFromResources(graphqlUrl);
            if htmlAsString is error {
                return {
                    body: htmlAsString.message()
                };
            }
            http:Response response = new;
            response.setPayload(htmlAsString, CONTENT_TYPE_TEXT_HTML);
            return response;
        }
    };
    return graphiqlService;
}

isolated function getEndpoints(int|http:Listener listenTo, *ListenerConfiguration configuration)
returns [string, string] {
    ListenerSecureSocket? secureSocket = ();
    int port;
    if listenTo is int {
        port = listenTo;
        secureSocket = configuration.secureSocket;
    } else {
        port = listenTo.getPort();
        secureSocket = listenTo.getConfig().secureSocket;
    }

    if secureSocket is () {
        return [string `http://${LOCALHOST}:${port}`, string `ws://${LOCALHOST}:${port}`];
    }
    return [string `https://${LOCALHOST}:${port}`, string `wss://${LOCALHOST}:${port}`];
}

isolated function validateHttpVersion(http:Listener httpListener) returns Error? {
    string httpVersion = httpListener.getConfig().httpVersion;
    if httpVersion !is http:HTTP_1_1|http:HTTP_1_0 {
        string message =
            string `GraphQL subscriptions are only supported over HTTP/1.1 or HTTP/1.0. Found ${httpVersion}`;
        return error Error(message);
    }
}

isolated function attachHttpServiceToGraphqlService(Service s, HttpService httpService) = @java:Method {
    'class: "io.ballerina.stdlib.graphql.runtime.engine.ListenerUtils"
} external;

isolated function getHttpServiceFromGraphqlService(Service s) returns HttpService? =
@java:Method {
    'class: "io.ballerina.stdlib.graphql.runtime.engine.ListenerUtils"
} external;

isolated function attachGraphiqlServiceToGraphqlService(Service s, HttpService httpService) = @java:Method {
    'class: "io.ballerina.stdlib.graphql.runtime.engine.ListenerUtils"
} external;

isolated function getGraphiqlServiceFromGraphqlService(Service s) returns HttpService? =
@java:Method {
    'class: "io.ballerina.stdlib.graphql.runtime.engine.ListenerUtils"
} external;

isolated function validateGraphiqlPath(string path) returns Error? = @java:Method {
    'class: "io.ballerina.stdlib.graphql.runtime.engine.ListenerUtils"
} external;

isolated function getHtmlContentFromResources(string graphqlUrl, string? subscriptionUrl = ())
    returns string|Error = @java:Method {
    'class: "io.ballerina.stdlib.graphql.runtime.engine.ListenerUtils"
} external;

isolated function getBasePath(string[]|string gqlBasePath) returns string = @java:Method {
    'class: "io.ballerina.stdlib.graphql.runtime.engine.ListenerUtils"
} external;

isolated function attachWebsocketServiceToGraphqlService(Service s, UpgradeService wsService) = @java:Method {
    'class: "io.ballerina.stdlib.graphql.runtime.engine.ListenerUtils"
} external;

isolated function getWebsocketServiceFromGraphqlService(Service s) returns UpgradeService? =
@java:Method {
    'class: "io.ballerina.stdlib.graphql.runtime.engine.ListenerUtils"
} external;
