// Copyright (c) 2026 WSO2 LLC. (http://www.wso2.com).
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

// NOTE: All the tokens/credentials used in this test are dummy tokens/credentials and used only for testing purposes.

import ballerina/graphql_test_common as common;
import ballerina/test;
import ballerina/websocket;

const SUBSCRIPTION_DOCUMENT = "subscription { messages }";

@test:Config {
    groups: ["auth", "subscriptions"]
}
isolated function testNoAuthSubscriptionSuccess() returns error? {
    check assertSubscriptionSuccess(getWsClient("/noAuthSubscription"));
    check assertSubscriptionSuccess(getWsClient("/noAuthSubscription", auth = {token: JWT3}));
}

@test:Config {
    groups: ["auth", "subscriptions"]
}
isolated function testBasicAuthSubscriptionAuthSuccess() returns error? {
    check assertSubscriptionSuccess(getWsClient("/basicAuthSubscription",
        auth = {username: "alice", password: "xxx"}));
}

@test:Config {
    groups: ["auth", "subscriptions"]
}
isolated function testBasicAuthSubscriptionAuthzFailure() {
    assertUpgradeForbidden(getWsClient("/basicAuthSubscription", auth = {username: "bob", password: "yyy"}));
}

@test:Config {
    groups: ["auth", "subscriptions"]
}
isolated function testBasicAuthSubscriptionAuthnFailure() {
    assertUpgradeUnauthorized(getWsClient("/basicAuthSubscription"));
    assertUpgradeUnauthorized(getWsClient("/basicAuthSubscription", auth = {username: "peter", password: "123"}));
    assertUpgradeUnauthorized(getWsClient("/basicAuthSubscription", auth = {username: "alice", password: "yyy"}));
    assertUpgradeUnauthorized(getWsClient("/basicAuthSubscription", auth = {token: JWT1}));
}

@test:Config {
    groups: ["auth", "subscriptions"]
}
isolated function testJwtAuthSubscriptionAuthSuccess() returns error? {
    check assertSubscriptionSuccess(getWsClient("/jwtAuthSubscription", auth = {token: JWT1}));
}

@test:Config {
    groups: ["auth", "subscriptions"]
}
isolated function testJwtAuthSubscriptionAuthzFailure() {
    assertUpgradeForbidden(getWsClient("/jwtAuthSubscription", auth = {token: JWT2}));
}

@test:Config {
    groups: ["auth", "subscriptions"]
}
isolated function testJwtAuthSubscriptionAuthnFailure() {
    assertUpgradeUnauthorized(getWsClient("/jwtAuthSubscription"));
    assertUpgradeUnauthorized(getWsClient("/jwtAuthSubscription", auth = {token: JWT3}));
    assertUpgradeUnauthorized(getWsClient("/jwtAuthSubscription", auth = {username: "alice", password: "xxx"}));
}

@test:Config {
    groups: ["auth", "subscriptions"]
}
function testContextInitNotExecutedForUnauthenticatedSubscription() returns error? {
    int initialCount = getContextInitCallCount();
    assertUpgradeUnauthorized(getWsClient("/basicAuthSubscriptionWithContextInit"));
    assertUpgradeForbidden(getWsClient("/basicAuthSubscriptionWithContextInit",
        auth = {username: "bob", password: "yyy"}));
    test:assertEquals(getContextInitCallCount(), initialCount);

    check assertSubscriptionSuccess(getWsClient("/basicAuthSubscriptionWithContextInit",
        auth = {username: "alice", password: "xxx"}));
    test:assertEquals(getContextInitCallCount(), initialCount + 1);
}

isolated function getWsClient(string path, websocket:ClientAuthConfig? auth = ())
returns websocket:Client|websocket:Error {
    websocket:ClientConfiguration config = {
        subProtocols: [common:GRAPHQL_TRANSPORT_WS],
        secureSocket: {
            cert: {
                path: TRUSTSTORE_PATH,
                password: "ballerina"
            }
        }
    };
    if auth is websocket:ClientAuthConfig {
        config.auth = auth;
    }
    return new ("wss://localhost:9091" + path, config);
}

isolated function assertSubscriptionSuccess(websocket:Client|websocket:Error wsClient) returns error? {
    if wsClient is websocket:Error {
        test:assertFail("WebSocket upgrade failed: " + wsClient.message());
    }
    check common:initiateGraphqlWsConnection(wsClient);
    check common:sendSubscriptionMessage(wsClient, SUBSCRIPTION_DOCUMENT);
    check common:validateNextMessage(wsClient, {data: {messages: "Hello"}});
    check common:validateNextMessage(wsClient, {data: {messages: "World"}});
}

// The declarative auth failures are reported with the `400 Bad Request` status code, which is the status code used for
// the auth failures of the queries and the mutations.
isolated function assertUpgradeUnauthorized(websocket:Client|websocket:Error wsClient) {
    assertUpgradeFailure(wsClient);
}

isolated function assertUpgradeForbidden(websocket:Client|websocket:Error wsClient) {
    assertUpgradeFailure(wsClient);
}

isolated function assertUpgradeFailure(websocket:Client|websocket:Error wsClient) {
    if wsClient is websocket:Client {
        test:assertFail("Expected the WebSocket upgrade to be rejected");
    }
    test:assertTrue(wsClient.message().includes("400 Bad Request"), wsClient.message());
}
