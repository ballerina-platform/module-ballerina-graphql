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

import ballerina/graphql;
import ballerina/graphql_test_common as common;
import ballerina/observe;
import ballerina/observe.mockextension;
import ballerina/test;

const OBSERVABILITY_URL = "http://localhost:9090/observability";
const CACHE_URL = "http://localhost:9090/observability_cache";
const INTERCEPTOR_URL = "http://localhost:9090/observability_interceptor";
const FAILING_INTERCEPTOR_URL = "http://localhost:9090/observability_failing_interceptor";
const SUBSCRIPTION_URL = "http://localhost:9091/observability_subscription";

type SubscriptionChildData record {|
    int id;
|};

type SubscriptionParentData record {|
    int id;
    SubscriptionChildData child;
|};

type SubscriptionParentsResponse record {|
    record {|
        SubscriptionParentData parents;
    |} data;
|};

function getNewSpans(string serviceName, int beforeCount) returns mockextension:Span[] {
    mockextension:Span[] allSpans = mockextension:getFinishedSpans(serviceName);
    if allSpans.length() <= beforeCount {
        return [];
    }
    return allSpans.slice(beforeCount);
}

function findSpanByOperation(mockextension:Span[] spans, string operationName) returns mockextension:Span {
    foreach mockextension:Span span in spans {
        if span.operationName == operationName {
            return span;
        }
    }
    test:assertFail(string `Expected span with operationName '${operationName}'`);
}

function hasTag(mockextension:Tag[] tags, string tagKey, string tagValue) returns boolean {
    foreach mockextension:Tag tag in tags {
        if tag.key == tagKey && tag.value == tagValue {
            return true;
        }
    }
    return false;
}

function assertCounterExistsWithTag(mockextension:Metrics metrics, string counterName, string tagKey, string tagValue) {
    foreach mockextension:Counter counter in metrics.counters {
        if counter.id.name == counterName && hasTag(counter.id.tags, tagKey, tagValue) && counter.value > 0 {
            return;
        }
    }
    test:assertFail(string `Expected counter '${counterName}' with tag '${tagKey}=${tagValue}'`);
}

function assertNoCounterWithTag(mockextension:Metrics metrics, string counterName, string tagKey, string tagValue) {
    foreach mockextension:Counter counter in metrics.counters {
        if counter.id.name == counterName && hasTag(counter.id.tags, tagKey, tagValue) {
            test:assertFail(string `Did not expect counter '${counterName}' with tag '${tagKey}=${tagValue}'`);
        }
    }
}

@test:Config {}
function testObservabilityFlagsEnabled() {
    test:assertTrue(observe:isObservabilityEnabled());
    test:assertTrue(observe:isTracingEnabled());
    test:assertTrue(observe:isMetricsEnabled());
}

@test:Config {}
function testParallelNestedIsolatedFieldsTracing() returns error? {
    int docBefore = mockextension:getFinishedSpans("graphql:Document").length();
    int parentBefore = mockextension:getFinishedSpans("parent").length();
    int childBefore = mockextension:getFinishedSpans("child").length();
    int idBefore = mockextension:getFinishedSpans("id").length();

    json firstResponse = check common:getJsonPayloadFromService(OBSERVABILITY_URL, "{ parent { id } }");
    test:assertEquals(firstResponse, {data: {parent: {id: 1}}});

    int docBeforeNested = mockextension:getFinishedSpans("graphql:Document").length();
    int parentBeforeNested = mockextension:getFinishedSpans("parent").length();
    int childBeforeNested = mockextension:getFinishedSpans("child").length();
    int idBeforeNested = mockextension:getFinishedSpans("id").length();

    json nestedResponse = check common:getJsonPayloadFromService(OBSERVABILITY_URL, "{ parent { id child { id } } }");
    test:assertEquals(nestedResponse, {data: {parent: {id: 1, child: {id: 1}}}});

    mockextension:Span[] nestedDocSpans = getNewSpans("graphql:Document", docBeforeNested);
    mockextension:Span[] nestedParentSpans = getNewSpans("parent", parentBeforeNested);
    mockextension:Span[] nestedChildSpans = getNewSpans("child", childBeforeNested);
    mockextension:Span[] nestedIdSpans = getNewSpans("id", idBeforeNested);

    mockextension:Span validationSpan = findSpanByOperation(nestedDocSpans, "validation");
    mockextension:Span executionSpan = findSpanByOperation(nestedDocSpans, "execution");
    test:assertEquals(validationSpan.tags["protocol"], "graphql");
    test:assertEquals(validationSpan.tags["src.resource.path"], "validation");
    test:assertEquals(executionSpan.tags["protocol"], "graphql");
    test:assertEquals(executionSpan.tags["src.resource.path"], "execution");
    test:assertEquals(executionSpan.tags["src.resource.accessor"], "query");
    test:assertEquals(validationSpan.traceId, executionSpan.traceId);

    test:assertEquals(nestedParentSpans.length(), 1);
    test:assertEquals(nestedChildSpans.length(), 1);
    test:assertEquals(nestedIdSpans.length(), 2);

    mockextension:Span parentSpan = nestedParentSpans[0];
    mockextension:Span childSpan = nestedChildSpans[0];
    test:assertEquals(parentSpan.traceId, executionSpan.traceId);
    test:assertEquals(parentSpan.parentId, executionSpan.spanId);
    test:assertEquals(childSpan.traceId, executionSpan.traceId);
    test:assertEquals(childSpan.parentId, parentSpan.spanId);

    boolean foundParentId = false;
    boolean foundChildId = false;
    foreach mockextension:Span idSpan in nestedIdSpans {
        test:assertEquals(idSpan.traceId, executionSpan.traceId);
        if idSpan.parentId == parentSpan.spanId {
            foundParentId = true;
        } else if idSpan.parentId == childSpan.spanId {
            foundChildId = true;
        }
    }
    test:assertTrue(foundParentId, "Expected id span under parent span");
    test:assertTrue(foundChildId, "Expected id span under child span");

    int parentBeforeAlias = mockextension:getFinishedSpans("parent").length();
    int idBeforeAlias = mockextension:getFinishedSpans("id").length();
    json aliasResponse = check common:getJsonPayloadFromService(OBSERVABILITY_URL, "{ parent { id id2: id } }");
    test:assertEquals(aliasResponse, {data: {parent: {id: 1, id2: 1}}});

    mockextension:Span[] aliasParentSpans = getNewSpans("parent", parentBeforeAlias);
    mockextension:Span[] aliasIdSpans = getNewSpans("id", idBeforeAlias);
    test:assertEquals(aliasParentSpans.length(), 1);
    test:assertEquals(aliasIdSpans.length(), 2);
    foreach mockextension:Span idSpan in aliasIdSpans {
        test:assertEquals(idSpan.parentId, aliasParentSpans[0].spanId);
    }

    json followUpResponse = check common:getJsonPayloadFromService(OBSERVABILITY_URL, "{ parent { id } }");
    test:assertEquals(followUpResponse, {data: {parent: {id: 1}}});
    mockextension:Span[] allDocSpans = getNewSpans("graphql:Document", docBefore);
    int validationCount = 0;
    int executionCount = 0;
    foreach mockextension:Span span in allDocSpans {
        if span.operationName == "validation" {
            validationCount += 1;
        } else if span.operationName == "execution" {
            executionCount += 1;
        }
    }
    test:assertEquals(validationCount, 4);
    test:assertEquals(executionCount, 4);
    test:assertEquals(getNewSpans("parent", parentBefore).length(), 4);
    test:assertEquals(getNewSpans("child", childBefore).length(), 1);
    test:assertEquals(getNewSpans("id", idBefore).length(), 6);
}

@test:Config {}
function testRecordContainingServiceObjectTracing() returns error? {
    int docBefore = mockextension:getFinishedSpans("graphql:Document").length();
    int recParentBefore = mockextension:getFinishedSpans("recParent").length();
    int labelBefore = mockextension:getFinishedSpans("label").length();
    int childBefore = mockextension:getFinishedSpans("child").length();
    int idBefore = mockextension:getFinishedSpans("id").length();

    json response = check common:getJsonPayloadFromService(OBSERVABILITY_URL, "{ recParent { label child { id } } }");
    test:assertEquals(response, {data: {recParent: {label: "rec", child: {id: 1}}}});

    mockextension:Span executionSpan = findSpanByOperation(getNewSpans("graphql:Document", docBefore), "execution");
    mockextension:Span[] recParentSpans = getNewSpans("recParent", recParentBefore);
    mockextension:Span[] labelSpans = getNewSpans("label", labelBefore);
    mockextension:Span[] childSpans = getNewSpans("child", childBefore);
    mockextension:Span[] idSpans = getNewSpans("id", idBefore);

    test:assertEquals(recParentSpans.length(), 1);
    test:assertEquals(labelSpans.length(), 0);
    test:assertEquals(childSpans.length(), 0);
    test:assertEquals(idSpans.length(), 1);

    test:assertEquals(recParentSpans[0].parentId, executionSpan.spanId);
    test:assertEquals(idSpans[0].parentId, recParentSpans[0].spanId);
}

@test:Config {}
function testHierarchicalResourceTracing() returns error? {
    int docBefore = mockextension:getFinishedSpans("graphql:Document").length();
    int hierBefore = mockextension:getFinishedSpans("hier").length();
    int childBefore = mockextension:getFinishedSpans("child").length();
    int idBefore = mockextension:getFinishedSpans("id").length();

    json response = check common:getJsonPayloadFromService(OBSERVABILITY_URL, "{ hier { child { id } } }");
    test:assertEquals(response, {data: {hier: {child: {id: 1}}}});

    mockextension:Span executionSpan = findSpanByOperation(getNewSpans("graphql:Document", docBefore), "execution");
    mockextension:Span[] hierSpans = getNewSpans("hier", hierBefore);
    mockextension:Span[] childSpans = getNewSpans("child", childBefore);
    mockextension:Span[] idSpans = getNewSpans("id", idBefore);

    test:assertEquals(hierSpans.length(), 0);
    test:assertEquals(childSpans.length(), 1);
    test:assertEquals(idSpans.length(), 1);
    test:assertEquals(childSpans[0].parentId, executionSpan.spanId);
    test:assertEquals(idSpans[0].parentId, childSpans[0].spanId);
}

@test:Config {}
function testMutationTracing() returns error? {
    int docBefore = mockextension:getFinishedSpans("graphql:Document").length();
    int mutationBefore = mockextension:getFinishedSpans("createParent").length();
    int childBefore = mockextension:getFinishedSpans("child").length();
    int idBefore = mockextension:getFinishedSpans("id").length();

    string document = "mutation CreateOp { createParent { id child { id } } }";
    json response = check common:getJsonPayloadFromService(OBSERVABILITY_URL, document, operationName = "CreateOp");
    test:assertEquals(response, {data: {createParent: {id: 1, child: {id: 1}}}});

    mockextension:Span executionSpan = findSpanByOperation(getNewSpans("graphql:Document", docBefore), "execution");
    test:assertEquals(executionSpan.tags["src.resource.accessor"], "mutation");

    mockextension:Span[] mutationSpans = getNewSpans("createParent", mutationBefore);
    mockextension:Span[] childSpans = getNewSpans("child", childBefore);
    mockextension:Span[] idSpans = getNewSpans("id", idBefore);

    test:assertEquals(mutationSpans.length(), 1);
    test:assertEquals(childSpans.length(), 1);
    test:assertEquals(idSpans.length(), 2);
    test:assertEquals(mutationSpans[0].parentId, executionSpan.spanId);
    test:assertEquals(childSpans[0].parentId, mutationSpans[0].spanId);
    boolean foundMutationId = false;
    boolean foundChildId = false;
    foreach mockextension:Span idSpan in idSpans {
        if idSpan.parentId == mutationSpans[0].spanId {
            foundMutationId = true;
        } else if idSpan.parentId == childSpans[0].spanId {
            foundChildId = true;
        }
    }
    test:assertTrue(foundMutationId, "Expected id span under createParent span");
    test:assertTrue(foundChildId, "Expected id span under child span");
}

@test:Config {}
function testCacheMissAndHitTracing() returns error? {
    int docBeforeMiss = mockextension:getFinishedSpans("graphql:Document").length();
    int cacheBeforeMiss = mockextension:getFinishedSpans("cachedParent.cache").length();

    json missResponse = check common:getJsonPayloadFromService(CACHE_URL, "{ cachedParent { id child { id } } }");
    test:assertEquals(missResponse, {data: {cachedParent: {id: 1, child: {id: 1}}}});

    mockextension:Span missExecutionSpan = findSpanByOperation(getNewSpans("graphql:Document", docBeforeMiss),
            "execution");
    mockextension:Span[] missCacheSpans = getNewSpans("cachedParent.cache", cacheBeforeMiss);
    test:assertEquals(missCacheSpans.length(), 1);
    test:assertEquals(missCacheSpans[0].operationName, "query");
    test:assertEquals(missCacheSpans[0].parentId, missExecutionSpan.spanId);

    int docBeforeHit = mockextension:getFinishedSpans("graphql:Document").length();
    int cacheBeforeHit = mockextension:getFinishedSpans("cachedParent.cache").length();
    int childCacheBeforeHit = mockextension:getFinishedSpans("child.cache").length();
    int idCacheBeforeHit = mockextension:getFinishedSpans("id.cache").length();

    json hitResponse = check common:getJsonPayloadFromService(CACHE_URL, "{ cachedParent { id child { id } } }");
    test:assertEquals(hitResponse, {data: {cachedParent: {id: 1, child: {id: 1}}}});

    mockextension:Span hitExecutionSpan = findSpanByOperation(getNewSpans("graphql:Document", docBeforeHit),
            "execution");
    mockextension:Span[] hitCacheSpans = getNewSpans("cachedParent.cache", cacheBeforeHit);
    mockextension:Span[] hitChildCacheSpans = getNewSpans("child.cache", childCacheBeforeHit);
    mockextension:Span[] hitIdCacheSpans = getNewSpans("id.cache", idCacheBeforeHit);
    test:assertEquals(hitCacheSpans.length(), 1);
    test:assertEquals(hitChildCacheSpans.length(), 1);
    test:assertEquals(hitIdCacheSpans.length(), 2);
    test:assertEquals(hitCacheSpans[0].operationName, "query");
    test:assertEquals(hitCacheSpans[0].tags["src.resource.path"], "cachedParent");
    test:assertEquals(hitCacheSpans[0].parentId, hitExecutionSpan.spanId);
    test:assertEquals(hitChildCacheSpans[0].parentId, hitCacheSpans[0].spanId);
    boolean foundCachedParentId = false;
    boolean foundCachedChildId = false;
    foreach mockextension:Span idSpan in hitIdCacheSpans {
        if idSpan.parentId == hitCacheSpans[0].spanId {
            foundCachedParentId = true;
        } else if idSpan.parentId == hitChildCacheSpans[0].spanId {
            foundCachedChildId = true;
        }
    }
    test:assertTrue(foundCachedParentId, "Expected id.cache span under cachedParent.cache span");
    test:assertTrue(foundCachedChildId, "Expected id.cache span under child.cache span");

    int recCacheBefore = mockextension:getFinishedSpans("cachedRecord.cache").length();
    int labelCacheBefore = mockextension:getFinishedSpans("label.cache").length();
    json recMiss = check common:getJsonPayloadFromService(CACHE_URL, "{ cachedRecord { label } }");
    json recHit = check common:getJsonPayloadFromService(CACHE_URL, "{ cachedRecord { label } }");
    test:assertEquals(recMiss, {data: {cachedRecord: {label: "cached"}}});
    test:assertEquals(recHit, {data: {cachedRecord: {label: "cached"}}});
    test:assertEquals(getNewSpans("cachedRecord.cache", recCacheBefore).length(), 2);
    test:assertEquals(getNewSpans("label.cache", labelCacheBefore).length(), 0);

    int hierCacheBefore = mockextension:getFinishedSpans("cachedHier.cache").length();
    json hierMiss = check common:getJsonPayloadFromService(CACHE_URL, "{ cachedHier { child { id } } }");
    json hierHit = check common:getJsonPayloadFromService(CACHE_URL, "{ cachedHier { child { id } } }");
    test:assertEquals(hierMiss, {data: {cachedHier: {child: {id: 1}}}});
    test:assertEquals(hierHit, {data: {cachedHier: {child: {id: 1}}}});
    test:assertEquals(getNewSpans("cachedHier.cache", hierCacheBefore).length(), 0);
}

@test:Config {}
function testPrefetchTracing() returns error? {
    int docBefore = mockextension:getFinishedSpans("graphql:Document").length();
    int prefetchBefore = mockextension:getFinishedSpans("prePreloadedItem").length();
    int fieldBefore = mockextension:getFinishedSpans("preloadedItem").length();

    json response = check common:getJsonPayloadFromService(OBSERVABILITY_URL, "{ preloadedItem(id: 7) }");
    test:assertEquals(response, {data: {preloadedItem: "item-7"}});

    mockextension:Span executionSpan = findSpanByOperation(getNewSpans("graphql:Document", docBefore), "execution");
    mockextension:Span[] prefetchSpans = getNewSpans("prePreloadedItem", prefetchBefore);
    mockextension:Span[] fieldSpans = getNewSpans("preloadedItem", fieldBefore);

    test:assertEquals(prefetchSpans.length(), 1);
    test:assertEquals(fieldSpans.length(), 1);
    test:assertEquals(prefetchSpans[0].operationName, "query");
    test:assertEquals(prefetchSpans[0].tags["src.resource.path"], "prePreloadedItem");
    test:assertEquals(prefetchSpans[0].parentId, executionSpan.spanId);
    test:assertEquals(fieldSpans[0].parentId, executionSpan.spanId);
}

@test:Config {}
function testInterceptorTracing() returns error? {
    int docBefore = mockextension:getFinishedSpans("graphql:Document").length();
    int interceptorBefore = mockextension:getFinishedSpans("TraceInterceptor").length();
    int interceptedBefore = mockextension:getFinishedSpans("intercepted").length();
    int idBefore = mockextension:getFinishedSpans("id").length();

    json response = check common:getJsonPayloadFromService(INTERCEPTOR_URL, "{ intercepted { id } }");
    test:assertEquals(response, {data: {intercepted: {id: 1}}});

    mockextension:Span executionSpan = findSpanByOperation(getNewSpans("graphql:Document", docBefore), "execution");
    mockextension:Span[] interceptorSpans = getNewSpans("TraceInterceptor", interceptorBefore);
    mockextension:Span[] interceptedSpans = getNewSpans("intercepted", interceptedBefore);
    mockextension:Span[] idSpans = getNewSpans("id", idBefore);

    test:assertEquals(interceptorSpans.length(), 2);
    test:assertEquals(interceptedSpans.length(), 1);
    test:assertEquals(idSpans.length(), 1);
    mockextension:Span? outerInterceptorSpan = ();
    mockextension:Span? innerInterceptorSpan = ();
    foreach mockextension:Span span in interceptorSpans {
        if span.parentId == executionSpan.spanId {
            outerInterceptorSpan = span;
        } else if span.parentId == interceptedSpans[0].spanId {
            innerInterceptorSpan = span;
        }
    }
    test:assertTrue(outerInterceptorSpan is mockextension:Span, "Expected outer TraceInterceptor under execution");
    test:assertTrue(innerInterceptorSpan is mockextension:Span, "Expected inner TraceInterceptor under intercepted");
    if outerInterceptorSpan is mockextension:Span && innerInterceptorSpan is mockextension:Span {
        test:assertEquals(interceptedSpans[0].parentId, outerInterceptorSpan.spanId);
        test:assertEquals(idSpans[0].parentId, innerInterceptorSpan.spanId);
    }

    int failingInterceptorBefore = mockextension:getFinishedSpans("FailingInterceptor").length();
    json failResponse = check common:getJsonPayloadFromService(FAILING_INTERCEPTOR_URL, "{ interceptedFail }");
    test:assertTrue(failResponse is map<json> && failResponse.hasKey("errors"));
    mockextension:Span[] failSpans = getNewSpans("FailingInterceptor", failingInterceptorBefore);
    test:assertEquals(failSpans.length(), 1);
    test:assertEquals(failSpans[0].tags["error"], "true");
    test:assertTrue(failSpans[0].tags.hasKey("error.message"));
}

@test:Config {}
function testValidationAndResolverErrorTracing() returns error? {
    int docBeforeValidationErr = mockextension:getFinishedSpans("graphql:Document").length();
    json invalidResponse = check common:getJsonPayloadFromService(OBSERVABILITY_URL, "{ unknownField }");
    test:assertTrue(invalidResponse is map<json> && invalidResponse.hasKey("errors"));

    mockextension:Span[] validationErrSpans = getNewSpans("graphql:Document", docBeforeValidationErr);
    mockextension:Span validationSpan = findSpanByOperation(validationErrSpans, "validation");
    test:assertEquals(validationSpan.tags["error"], "true");
    test:assertTrue(validationSpan.tags.hasKey("error.message"));

    int failingFieldBefore = mockextension:getFinishedSpans("failingField").length();
    json resolverErrResponse = check common:getJsonPayloadFromService(OBSERVABILITY_URL, "{ failingField }");
    test:assertTrue(resolverErrResponse is map<json> && resolverErrResponse.hasKey("errors"));

    mockextension:Span[] failingFieldSpans = getNewSpans("failingField", failingFieldBefore);
    test:assertEquals(failingFieldSpans.length(), 1);
    test:assertEquals(failingFieldSpans[0].tags["error"], "true");
    test:assertTrue(failingFieldSpans[0].tags.hasKey("error.message"));

    int constraintFieldBefore = mockextension:getFinishedSpans("positiveValue").length();
    json constraintErrResponse = check common:getJsonPayloadFromService(OBSERVABILITY_URL,
            "{ positiveValue(input: { value: 0 }) }");
    test:assertTrue(constraintErrResponse is map<json> && constraintErrResponse.hasKey("errors"));
    test:assertEquals(getNewSpans("positiveValue", constraintFieldBefore).length(), 0);
    json validConstraintResponse = check common:getJsonPayloadFromService(OBSERVABILITY_URL,
            "{ positiveValue(input: { value: 5 }) }");
    test:assertEquals(validConstraintResponse, {data: {positiveValue: 5}});
    test:assertEquals(getNewSpans("positiveValue", constraintFieldBefore).length(), 1);
}

function assertConcurrentSpanTrees(mockextension:Span[] docSpans, mockextension:Span[] parentSpans,
        mockextension:Span[] childSpans, mockextension:Span[] idSpans, int requestCount) {
    map<mockextension:Span> executionBySpanId = {};
    foreach mockextension:Span span in docSpans {
        if span.operationName == "execution" {
            executionBySpanId[span.spanId] = span;
        }
    }
    test:assertEquals(executionBySpanId.length(), requestCount);
    test:assertEquals(parentSpans.length(), requestCount);
    test:assertEquals(childSpans.length(), requestCount);
    test:assertEquals(idSpans.length(), requestCount * 2);

    map<mockextension:Span> parentByExecutionId = {};
    map<mockextension:Span> parentBySpanId = {};
    foreach mockextension:Span parentSpan in parentSpans {
        mockextension:Span? executionSpan = executionBySpanId[parentSpan.parentId];
        test:assertTrue(executionSpan is mockextension:Span,
                "Expected parent span to attach to a concurrent execution span");
        test:assertFalse(parentByExecutionId.hasKey(parentSpan.parentId),
                "Expected one parent span per execution span");
        if executionSpan is mockextension:Span {
            test:assertEquals(parentSpan.traceId, executionSpan.traceId);
        }
        parentByExecutionId[parentSpan.parentId] = parentSpan;
        parentBySpanId[parentSpan.spanId] = parentSpan;
    }
    test:assertEquals(parentByExecutionId.length(), requestCount);

    map<mockextension:Span> childByParentId = {};
    map<mockextension:Span> childBySpanId = {};
    foreach mockextension:Span childSpan in childSpans {
        mockextension:Span? parentSpan = parentBySpanId[childSpan.parentId];
        test:assertTrue(parentSpan is mockextension:Span,
                "Expected child span to attach to a concurrent parent span");
        test:assertFalse(childByParentId.hasKey(childSpan.parentId),
                "Expected one child span per parent span");
        if parentSpan is mockextension:Span {
            test:assertEquals(childSpan.traceId, parentSpan.traceId);
        }
        childByParentId[childSpan.parentId] = childSpan;
        childBySpanId[childSpan.spanId] = childSpan;
    }
    test:assertEquals(childByParentId.length(), requestCount);

    map<int> idCountByParentSpanId = {};
    map<int> idCountByChildSpanId = {};
    foreach mockextension:Span idSpan in idSpans {
        mockextension:Span? parentSpan = parentBySpanId[idSpan.parentId];
        mockextension:Span? childSpan = childBySpanId[idSpan.parentId];
        if parentSpan is mockextension:Span {
            test:assertEquals(idSpan.traceId, parentSpan.traceId);
            idCountByParentSpanId[idSpan.parentId] = (idCountByParentSpanId[idSpan.parentId] ?: 0) + 1;
        } else if childSpan is mockextension:Span {
            test:assertEquals(idSpan.traceId, childSpan.traceId);
            idCountByChildSpanId[idSpan.parentId] = (idCountByChildSpanId[idSpan.parentId] ?: 0) + 1;
        } else {
            test:assertFail("Expected id span to attach to a concurrent parent or child span");
        }
    }
    foreach mockextension:Span parentSpan in parentSpans {
        test:assertEquals(idCountByParentSpanId[parentSpan.spanId] ?: 0, 1);
    }
    foreach mockextension:Span childSpan in childSpans {
        test:assertEquals(idCountByChildSpanId[childSpan.spanId] ?: 0, 1);
    }
}

@test:Config {}
function testSubscriptionTracing() returns error? {
    int childBefore = mockextension:getFinishedSpans("child").length();
    int idBefore = mockextension:getFinishedSpans("id").length();

    graphql:Client graphqlClient = check new (SUBSCRIPTION_URL);
    stream<SubscriptionParentsResponse, graphql:ClientError?> events =
            check graphqlClient->subscribe("subscription { parents { id child { id } } }");
    SubscriptionParentsResponse[] received = [];
    check from SubscriptionParentsResponse response in events
        do {
            received.push(response);
        };
    check graphqlClient->close();

    SubscriptionParentsResponse[] expected = [
        {data: {parents: {id: 1, child: {id: 1}}}},
        {data: {parents: {id: 2, child: {id: 2}}}},
        {data: {parents: {id: 3, child: {id: 3}}}}
    ];
    test:assertEquals(received, expected);

    int eventCount = expected.length();
    mockextension:Span[] childSpans = getNewSpans("child", childBefore);
    mockextension:Span[] idSpans = getNewSpans("id", idBefore);
    test:assertEquals(childSpans.length(), eventCount);
    test:assertEquals(idSpans.length(), eventCount * 2);

    map<mockextension:Span> childBySpanId = {};
    foreach mockextension:Span childSpan in childSpans {
        childBySpanId[childSpan.spanId] = childSpan;
    }

    map<int> nestedIdCountByChildSpanId = {};
    int parentLevelIdCount = 0;
    foreach mockextension:Span idSpan in idSpans {
        mockextension:Span? childSpan = childBySpanId[idSpan.parentId];
        if childSpan is mockextension:Span {
            test:assertEquals(idSpan.traceId, childSpan.traceId);
            nestedIdCountByChildSpanId[idSpan.parentId] = (nestedIdCountByChildSpanId[idSpan.parentId] ?: 0) + 1;
        } else {
            parentLevelIdCount += 1;
        }
    }
    test:assertEquals(parentLevelIdCount, eventCount);
    foreach mockextension:Span childSpan in childSpans {
        test:assertFalse(childBySpanId.hasKey(childSpan.parentId),
                "Expected subscription child spans not to nest under previous event child spans");
        test:assertEquals(nestedIdCountByChildSpanId[childSpan.spanId] ?: 0, 1);
    }
}

@test:Config {
    dependsOn: [
        testParallelNestedIsolatedFieldsTracing,
        testRecordContainingServiceObjectTracing,
        testHierarchicalResourceTracing,
        testMutationTracing,
        testCacheMissAndHitTracing,
        testPrefetchTracing,
        testInterceptorTracing,
        testValidationAndResolverErrorTracing,
        testSubscriptionTracing
    ]
}
function testConcurrentRequestsAndMetrics() returns error? {
    int requestCount = 10;
    int docBefore = mockextension:getFinishedSpans("graphql:Document").length();
    int parentBefore = mockextension:getFinishedSpans("parent").length();
    int childBefore = mockextension:getFinishedSpans("child").length();
    int idBefore = mockextension:getFinishedSpans("id").length();

    future<json|error>[] futures = [];
    foreach int i in 0 ..< requestCount {
        future<json|error> requestFuture = start common:getJsonPayloadFromService(OBSERVABILITY_URL,
                "{ parent { id child { id } } }");
        futures.push(requestFuture);
    }
    foreach future<json|error> requestFuture in futures {
        json response = check wait requestFuture;
        test:assertEquals(response, {data: {parent: {id: 1, child: {id: 1}}}});
    }

    assertConcurrentSpanTrees(
            getNewSpans("graphql:Document", docBefore),
            getNewSpans("parent", parentBefore),
            getNewSpans("child", childBefore),
            getNewSpans("id", idBefore),
            requestCount
    );

    mockextension:Metrics metrics = mockextension:getMetrics();
    assertCounterExistsWithTag(metrics, "requests_total", "graphql_service_operation_type", "query");
    assertCounterExistsWithTag(metrics, "requests_total", "graphql_service_operation_type", "mutation");
    assertCounterExistsWithTag(metrics, "requests_total", "graphql_service_operation_type", "subscription");
    assertCounterExistsWithTag(metrics, "requests_total", "graphql_service_operation_name", "CreateOp");
    assertCounterExistsWithTag(metrics, "requests_total", "graphql_service_field_name", "Parent.id");
    assertCounterExistsWithTag(metrics, "requests_total", "graphql_service_field_name", "Parent.child");
    assertCounterExistsWithTag(metrics, "requests_total", "graphql_service_errors", "graphql_service_validation_error");
    assertCounterExistsWithTag(metrics, "requests_total", "graphql_service_errors", "graphql_service_execution_error");
    assertNoCounterWithTag(metrics, "requests_total", "graphql_service_field_name", "RecordParent.label");
    assertNoCounterWithTag(metrics, "requests_total", "graphql_service_field_name", "Query.cachedHier");
    assertNoCounterWithTag(metrics, "requests_total", "graphql_service_field_name", "Subscription.parents");

    boolean sawInProgressGauge = false;
    foreach mockextension:Gauge gauge in metrics.gauges {
        if gauge.id.name == "inprogress_requests" && hasTag(gauge.id.tags, "protocol", "graphql") {
            sawInProgressGauge = true;
            test:assertEquals(gauge.value, 0.0);
        }
    }
    test:assertTrue(sawInProgressGauge, "Expected at least one GraphQL inprogress_requests gauge");
}
