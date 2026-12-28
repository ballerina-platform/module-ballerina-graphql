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

import ballerina/constraint;
import ballerina/graphql;
import ballerina/graphql.dataloader;
import ballerina/http;

const ITEM_LOADER = "itemLoader";

type PositiveInput record {|
    @constraint:Int {
        minValue: 1
    }
    int value;
|};

type RecordParent record {|
    string label;
    Child child;
|};

type CachedRecord record {|
    string label;
    int extra?;
|};

isolated service class Child {
    private final int id;

    isolated function init(int id = 1) {
        self.id = id;
    }

    isolated resource function get id() returns int {
        return self.id;
    }
}

isolated service class Parent {
    private final int id;

    isolated function init(int id = 1) {
        self.id = id;
    }

    isolated resource function get id() returns int {
        return self.id;
    }

    isolated resource function get child() returns Child {
        return new (self.id);
    }
}

isolated readonly service class TraceInterceptor {
    *graphql:Interceptor;

    isolated remote function execute(graphql:Context context, graphql:Field 'field) returns anydata|error {
        return context.resolve('field);
    }
}

isolated readonly service class FailingInterceptor {
    *graphql:Interceptor;

    isolated remote function execute(graphql:Context context, graphql:Field 'field) returns anydata|error {
        return error("interceptor failure");
    }
}

isolated function itemLoaderFunction(readonly & anydata[] keys) returns anydata[]|error {
    anydata[] results = [];
    foreach anydata key in keys {
        results.push(string `item-${key.toString()}`);
    }
    return results;
}

isolated function initObservabilityContext(http:RequestContext requestContext, http:Request request)
        returns graphql:Context|error {
    graphql:Context ctx = new;
    ctx.registerDataLoader(ITEM_LOADER, new dataloader:DefaultDataLoader(itemLoaderFunction));
    return ctx;
}

@graphql:ServiceConfig {
    contextInit: initObservabilityContext
}
service /observability on observabilityListener {
    isolated resource function get parent() returns Parent {
        return new;
    }

    isolated resource function get recParent() returns RecordParent {
        return {
            label: "rec",
            child: new
        };
    }

    isolated resource function get hier/child() returns Child {
        return new;
    }

    isolated remote function createParent() returns Parent {
        return new;
    }

    isolated function prePreloadedItem(graphql:Context ctx, int id) {
        dataloader:DataLoader loader = ctx.getDataLoader(ITEM_LOADER);
        loader.add(id);
    }

    isolated resource function get preloadedItem(graphql:Context ctx, int id) returns string|error {
        dataloader:DataLoader loader = ctx.getDataLoader(ITEM_LOADER);
        return check loader.get(id);
    }

    isolated resource function get failingField() returns string|error {
        return error("resolver failed");
    }

    isolated resource function get positiveValue(PositiveInput input) returns int {
        return input.value;
    }
}

@graphql:ServiceConfig {
    cacheConfig: {
        enabled: true
    }
}
service /observability_cache on observabilityListener {
    isolated resource function get cachedParent() returns Parent {
        return new;
    }

    isolated resource function get cachedRecord() returns CachedRecord {
        return {
            label: "cached",
            extra: 42
        };
    }

    isolated resource function get cachedHier/child() returns Child {
        return new;
    }
}

@graphql:ServiceConfig {
    interceptors: new TraceInterceptor()
}
service /observability_interceptor on observabilityListener {
    isolated resource function get intercepted() returns Child {
        return new;
    }
}

@graphql:ServiceConfig {
    interceptors: new FailingInterceptor()
}
service /observability_failing_interceptor on observabilityListener {
    isolated resource function get interceptedFail() returns string {
        return "unreachable";
    }
}

service /observability_subscription on observabilitySubscriptionListener {
    isolated resource function get ping() returns string {
        return "pong";
    }

    isolated resource function subscribe parents() returns stream<Parent, error?> {
        Parent[] parents = [new (1), new (2), new (3)];
        return parents.toStream();
    }
}
