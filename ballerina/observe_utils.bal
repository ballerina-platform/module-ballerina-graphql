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

import ballerina/jballerina.java;
import ballerina/observe;

type TraceObserverContext record {|
    string serviceName = "graphql:Document";
    string operationType = "Document";
    string operationName;
    string? resourcePath = ();
    string moduleName = "graphql";
    string fileName;
    int startLine;
    int startColumn;
|};

type TraceInformation record {|
    string serviceName;
    string operationType;
|};

isolated function addFieldMetric(Field 'field) {
    if metricsEnabled {
        checkpanic observe:addTagToMetrics(GRAPHQL_FIELD_NAME, 'field.getQualifiedName());
    }
}

isolated function addObservabilityMetricsTags(string key, string value) {
    if metricsEnabled {
        checkpanic observe:addTagToMetrics(key, value);
    }
}

isolated function addTracingInformation(TraceObserverContext|TraceInformation traceInformation) returns handle? {
    if !tracingEnabled {
        return;
    }
    if traceInformation is TraceObserverContext {
        return createAndStartObserverContext(traceInformation.serviceName, traceInformation.operationType,
                traceInformation.operationName, traceInformation.resourcePath ?: traceInformation.operationName,
                traceInformation.moduleName, traceInformation.fileName, traceInformation.startLine,
                traceInformation.startColumn);
    }
    return createObserverContext(traceInformation.serviceName, traceInformation.operationType);
}

isolated function activateTracing(handle? observerContext) {
    if tracingEnabled && observerContext is handle {
        activateObserverContext(observerContext);
    }
}

isolated function stopTracing(handle? observerContext, error? err = ()) {
    if tracingEnabled && observerContext is handle {
        if err is () {
            stopObserverContext(observerContext);
        } else {
            stopObserverContextWithError(observerContext, err);
        }
    }
}

isolated function createObserverContext(string serviceName, string operationType) returns handle = @java:Method {
    'class: "io.ballerina.stdlib.graphql.runtime.engine.ListenerUtils"
} external;

isolated function createAndStartObserverContext(string serviceName, string operationType, string operationName,
        string resourcePath, string moduleName, string fileName, int startLine, int startColumn)
        returns handle = @java:Method {
    'class: "io.ballerina.stdlib.graphql.runtime.engine.ListenerUtils"
} external;

isolated function activateObserverContext(handle observerContext) = @java:Method {
    'class: "io.ballerina.stdlib.graphql.runtime.engine.ListenerUtils"
} external;

isolated function stopObserverContext(handle observerContext) = @java:Method {
    'class: "io.ballerina.stdlib.graphql.runtime.engine.ListenerUtils"
} external;

isolated function stopObserverContextWithError(handle observerContext, error err) = @java:Method {
    'class: "io.ballerina.stdlib.graphql.runtime.engine.ListenerUtils"
} external;
