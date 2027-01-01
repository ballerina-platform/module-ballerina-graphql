/*
 * Copyright (c) 2024, WSO2 LLC. (http://www.wso2.org).
 *
 * WSO2 LLC. licenses this file to you under the Apache License,
 * Version 2.0 (the "License"); you may not use this file except
 * in compliance with the License.
 * You may obtain a copy of the License at
 *
 *    http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing,
 * software distributed under the License is distributed on an
 * "AS IS" BASIS, WITHOUT WARRANTIES OR CONDITIONS OF ANY
 * KIND, either express or implied. See the License for the
 * specific language governing permissions and limitations
 * under the License.
 */

package io.ballerina.stdlib.graphql.runtime.observability;

import io.ballerina.runtime.observability.ObservabilityConstants;
import io.ballerina.runtime.observability.ObserverContext;

/**
 * This class will hold the observability context for GraphQL.
 *
 * @since 1.12.0
 */
public class GraphqlObserverContext extends ObserverContext {

    private final String operationName;
    private final String serviceName;
    private final ObserverContext previousContext;
    private static final String PROTOCOL = "graphql";

    /**
     * Creates a GraphQL observer context and captures the context previously on the current strand frame.
     *
     * @param operationName   the GraphQL operation name
     * @param serviceName     the GraphQL service or field name
     * @param previousContext the observer context previously installed on the current frame, used to restore the frame
     *                        when this context stops; unlike {@link #getParent()}, which skips finished or spanless
     *                        ancestors to locate the active tracing parent, this may be unstarted or already finished
     */
    public GraphqlObserverContext(String operationName, String serviceName, ObserverContext previousContext) {
        super();
        this.operationName = operationName;
        this.serviceName = serviceName;
        this.previousContext = previousContext;
        this.addTag(ObservabilityConstants.TAG_KEY_PROTOCOL, PROTOCOL);
    }

    /**
     * Returns the observer context previously installed on the current strand frame so it can be restored when this
     * context stops. Unlike {@link #getParent()}, which points to the nearest active span-bearing ancestor for tracing,
     * this may be an unstarted or finished context.
     *
     * @return the previous frame's observer context, or {@code null} if none was set
     */
    public ObserverContext getPreviousContext() {
        return previousContext;
    }

    @Override
    public String getOperationName() {
        return operationName;
    }

    @Override
    public String getServiceName() {
        return serviceName;
    }
}
