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

const CONTENT_TYPE_JSON = "application/json";
const CONTENT_TYPE_GQL = "application/graphql";
const CONTENT_TYPE_MULTIPART_FORM_DATA = "multipart/form-data";
const CONTENT_TYPE_TEXT_HTML = "text/html";
const HTTP_HOST_HEADER = "Host";

const PARAM_QUERY = "query";
const PARAM_OPERATION_NAME = "operationName";
const PARAM_VARIABLES = "variables";

const MULTIPART_OPERATIONS = "operations";
const MULITPART_MAP = "map";
const UPLOAD = "Upload";
const CONTENT_ENCODING = "Content-Encoding";

const SCHEMA_FIELD = "__schema";
const TYPE_NAME_FIELD = "__typename";
const TYPE_FIELD = "__type";

// Inline modes of a resolver
const INLINE = 1;
const INLINE_DIRECT = 2;

const SCHEMA_TYPE_NAME = "__Schema";
const TYPE_TYPE_NAME = "__Type";
const QUERY_TYPE_NAME = "Query";
const MUTATION_TYPE_NAME = "Mutation";
const SUBSCRIPTION_TYPE_NAME = "Subscription";

const NAME_ARGUMENT = "name";
const KEY_ARGUMENT = "key";
const DATA_FIELD = "data";
const ERRORS_FIELD = "errors";
const SUBSCRIPTION_FIELD = "subscriptionType";
const IS_DEPRECATED_FIELD = "isDeprecated";
const INCLUDE_DEPRECATED_ARGUMENT = "includeDeprecated";

// Scalar type names used in GraphQL
const INT = "Int";
const STRING = "String";
const FLOAT = "Float";
const BOOLEAN = "Boolean";
const DECIMAL = "Decimal";

// Default directive names used in GraphQL
const SKIP = "skip";
const INCLUDE = "include";

// Message types related to graphql-transport-ws subscription protocol
const WS_INIT = "connection_init";
const WS_ACK = "connection_ack";
const WS_PING = "ping";
const WS_PONG = "pong";
const WS_SUBSCRIBE = "subscribe";
const WS_NEXT = "next";
const WS_ERROR = "error";
const WS_COMPLETE = "complete";

// Subprotocol constants used in headers
const GRAPHQL_TRANSPORT_WS = "graphql-transport-ws";
const WS_SUB_PROTOCOL = "Sec-WebSocket-Protocol";

// Fields of the graphql-transport-ws protocol messages
const WS_MESSAGE_TYPE_FIELD = "type";
const WS_MESSAGE_ID_FIELD = "id";
const WS_MESSAGE_PAYLOAD_FIELD = "payload";

// URL schemes used to resolve the WebSocket URL of the GraphQL client
const HTTP_SCHEME_PREFIX = "http://";
const HTTPS_SCHEME_PREFIX = "https://";
const WS_SCHEME_PREFIX = "ws://";
const WSS_SCHEME_PREFIX = "wss://";
const SCHEME_SEPARATOR = "://";

// Error messages used in the GraphQL client
const INVALID_DOCUMENT_MESSAGE = "Invalid GraphQL document provided";
const MULTIPLE_OPERATIONS_MESSAGE = "Must provide operation name if query contains multiple operations.";
const INVALID_RECONNECT_CONFIG_MESSAGE = "Invalid reconnect configuration";
const INVALID_KEEPALIVE_CONFIG_MESSAGE = "Invalid keep-alive configuration";
const CLIENT_ALREADY_CLOSED_MESSAGE = "The GraphQL client is already closed";
const HANDSHAKE_TIMED_OUT_MESSAGE = "GraphQL subscription handshake timed out while waiting for the connection_ack message";
const CONNECTION_DROPPED_MESSAGE = "The GraphQL subscription connection was closed abnormally";
const RECONNECTION_EXHAUSTED_MESSAGE = "The GraphQL subscription connection was lost and could not be re-established";
const SUBSCRIPTION_SERVER_ERROR_MESSAGE = "The server responded with an error for the subscription";
const INVALID_SUBSCRIPTION_MESSAGE = "Invalid message received for the subscription";
const KEEPALIVE_TIMEOUT_MESSAGE = "The GraphQL subscription server stopped responding to the keep-alive ping messages";

// Consecutive silent keep-alive cycles before a connection is treated as dead.
const int KEEPALIVE_MAX_MISSED_PROBES = 3;

// The time to wait for the peer's close-frame echo when closing the subscription connection.
// Kept short and best-effort: the background reader may consume the echo, and the connection is
// torn down regardless, so close() must not block on (or fail because of) a missing echo.
const decimal GRACEFUL_CLOSE_TIMEOUT = 5;

// Default idle-read timeout applied when the user has not configured `websocketConfig.readTimeout`.
// Bounds `readMessage()` so a connection that goes silent without a close frame is periodically
// re-checked instead of blocking forever; a `ReadTimedOutError` is treated as a retry, not a failure.
const decimal DEFAULT_IDLE_READ_TIMEOUT = 30;

// Constants used in the executor visitor
const OPERATION_TYPE = "operationType";
const PATH = "path";

// Constants related to the DataLoader
const DEFAULT_PREFETCH_METHOD_NAME_PREFIX = "pre";
const int LOWERCASE_A_CODE_POINT = 97;
const int LOWERCASE_Z_CODE_POINT = 122;

// Localhost
const LOCALHOST = "localhost";

// Observability Metrics
const GRAPHQL_OPERATION_NAME = "graphql_service_operation_name";
const GRAPHQL_OPERATION_TYPE = "graphql_service_operation_type";
const GRAPHQL_ERRORS = "graphql_service_errors";
const GRAPHQL_FIELD_NAME = "graphql_service_field_name";

const GRAPHQL_PARSING_ERROR = "graphql_service_parsing_error";
const GRAPHQL_VALIDATION_ERROR = "graphql_service_validation_error";
const GRAPHQL_EXECUTION_ERROR = "graphql_service_execution_error";
const GRPAHQL_ANONYMOUS_OPERATION = "anonymous";

// Observability Tracing
const OPERATION_VALIDATION = "validation";
const OPERATION_EXECUTION = "execution";

// Document Standardization constants
const TAB_CODE_POINT = 9;
const LINE_FEED_CODE_POINT = 10;
const CARRIAGE_RETURN_CODE_POINT = 13;
const SPACE_CODE_POINT = 32;
const QUOTE_CODE_POINT = 34;
const HASH_CODE_POINT = 35;
const BACKSLASH_CODE_POINT = 92;
const CLOSE_BRACKET_CODE_POINT = 93;
const CLOSE_BRACE_CODE_POINT = 125;
