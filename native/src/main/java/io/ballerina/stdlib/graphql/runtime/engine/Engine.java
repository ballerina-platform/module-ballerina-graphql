/*
 * Copyright (c) 2020, WSO2 Inc. (http://www.wso2.org) All Rights Reserved.
 *
 * WSO2 Inc. licenses this file to you under the Apache License,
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

package io.ballerina.stdlib.graphql.runtime.engine;

import io.ballerina.runtime.api.Environment;
import io.ballerina.runtime.api.Runtime;
import io.ballerina.runtime.api.creators.ErrorCreator;
import io.ballerina.runtime.api.creators.TypeCreator;
import io.ballerina.runtime.api.creators.ValueCreator;
import io.ballerina.runtime.api.types.IntersectionType;
import io.ballerina.runtime.api.types.MethodType;
import io.ballerina.runtime.api.types.PredefinedTypes;
import io.ballerina.runtime.api.types.RemoteMethodType;
import io.ballerina.runtime.api.types.ResourceMethodType;
import io.ballerina.runtime.api.types.ServiceType;
import io.ballerina.runtime.api.types.Type;
import io.ballerina.runtime.api.types.TypeTags;
import io.ballerina.runtime.api.types.UnionType;
import io.ballerina.runtime.api.utils.StringUtils;
import io.ballerina.runtime.api.utils.TypeUtils;
import io.ballerina.runtime.api.values.BArray;
import io.ballerina.runtime.api.values.BError;
import io.ballerina.runtime.api.values.BMap;
import io.ballerina.runtime.api.values.BObject;
import io.ballerina.runtime.api.values.BString;
import io.ballerina.runtime.observability.ObserveUtils;
import io.ballerina.runtime.observability.ObserverContext;
import io.ballerina.stdlib.graphql.commons.types.Schema;
import io.ballerina.stdlib.graphql.runtime.exception.ConstraintValidationException;
import io.ballerina.stdlib.graphql.runtime.exception.IdTypeInputValidationException;

import java.io.ByteArrayInputStream;
import java.io.IOException;
import java.io.ObjectInputStream;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.Base64;
import java.util.HashMap;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;

import static io.ballerina.runtime.observability.ObservabilityConstants.KEY_OBSERVER_CONTEXT;
import static io.ballerina.stdlib.graphql.commons.utils.TypeUtils.removeEscapeCharacter;
import static io.ballerina.stdlib.graphql.runtime.engine.ArgumentHandler.getEffectiveType;
import static io.ballerina.stdlib.graphql.runtime.engine.EngineUtils.COLON;
import static io.ballerina.stdlib.graphql.runtime.engine.EngineUtils.GET_ACCESSOR;
import static io.ballerina.stdlib.graphql.runtime.engine.EngineUtils.INTERCEPTOR_EXECUTE;
import static io.ballerina.stdlib.graphql.runtime.engine.EngineUtils.NAME_FIELD;
import static io.ballerina.stdlib.graphql.runtime.engine.EngineUtils.OPERATION_QUERY;
import static io.ballerina.stdlib.graphql.runtime.engine.EngineUtils.OPERATION_SUBSCRIPTION;
import static io.ballerina.stdlib.graphql.runtime.engine.EngineUtils.RESOURCE_CONFIG;
import static io.ballerina.stdlib.graphql.runtime.engine.EngineUtils.SUBSCRIBE_ACCESSOR;
import static io.ballerina.stdlib.graphql.runtime.utils.ModuleUtils.getModule;
import static io.ballerina.stdlib.graphql.runtime.utils.Utils.ERROR_TYPE;
import static io.ballerina.stdlib.graphql.runtime.utils.Utils.INTERNAL_NODE;
import static io.ballerina.stdlib.graphql.runtime.utils.Utils.createError;
import static io.ballerina.stdlib.graphql.runtime.utils.Utils.handleFailureAndExit;

/**
 * This handles Ballerina GraphQL Engine.
 */
public class Engine {
    public static final String RESOURCE_MAP = "graphql.resourceMap";
    private static final int MAX_CACHED_SERVICE_TYPES = 1024;
    // Inline service objects create a new service type per request, and method types reference their service type,
    // so entries cannot be weak. Bound the cache with LRU eviction instead. Access must synchronize on the map.
    private static final Map<TypeKey, ServiceMethods> SERVICE_METHODS =
            new LinkedHashMap<>(MAX_CACHED_SERVICE_TYPES, 0.75f, true) {
                @Override
                protected boolean removeEldestEntry(Map.Entry<TypeKey, ServiceMethods> eldest) {
                    return size() > MAX_CACHED_SERVICE_TYPES;
                }
            };
    private static final long INLINE = 1;
    private static final long INLINE_DIRECT = 2;
    private static final BString INLINE_FIELD = StringUtils.fromString("inline");
    private static final BString INTERCEPTORS_FIELD = StringUtils.fromString("interceptors");
    private static final BString PREFETCH_METHOD_NAME_FIELD = StringUtils.fromString("prefetchMethodName");
    private static final BString CACHE_CONFIG_FIELD = StringUtils.fromString("cacheConfig");
    private static final String DEFAULT_PREFETCH_METHOD_NAME_PREFIX = "pre";
    private static volatile BString resourceConfigIdentifier;

    private Engine() {
    }

    public static Object createSchema(BString schemaString) {
        try {
            Schema schema = getDecodedSchema(schemaString);
            SchemaRecordGenerator schemaRecordGenerator = new SchemaRecordGenerator(schema);
            return schemaRecordGenerator.getSchemaRecord();
        } catch (BError e) {
            return createError("Error occurred while creating the schema", ERROR_TYPE, e);
        } catch (NullPointerException e) {
            return createError("Failed to generate schema", ERROR_TYPE);
        }
    }

    public static Schema getDecodedSchema(BString schemaBString) {
        if (schemaBString == null) {
            throw createError("Schema generation failed due to null schema string", ERROR_TYPE);
        }
        if (schemaBString.getValue().isBlank() || schemaBString.getValue().isEmpty()) {
            throw createError("Schema generation failed due to empty schema string", ERROR_TYPE);
        }
        String schemaString = schemaBString.getValue();
        byte[] decodedString = Base64.getDecoder().decode(schemaString.getBytes(StandardCharsets.UTF_8));
        try {
            ByteArrayInputStream byteStream = new ByteArrayInputStream(decodedString);
            ObjectInputStream inputStream = new ObjectInputStream(byteStream);
            return (Schema) inputStream.readObject();
        } catch (IOException | ClassNotFoundException e) {
            BError cause = ErrorCreator.createError(StringUtils.fromString(e.getMessage()));
            throw createError("Schema generation failed due to exception", ERROR_TYPE, cause);
        }
    }

    public static Object executeSubscriptionResource(Environment environment, BObject context, BObject service,
                                                     BObject fieldObject, BObject responseGenerator,
                                                     boolean validation) {
        BString fieldName = fieldObject.getObjectValue(INTERNAL_NODE).getStringValue(NAME_FIELD);
        ServiceType serviceType = (ServiceType) TypeUtils.getType(service);
        for (ResourceMethodType resourceMethod : serviceType.getResourceMethods()) {
            if (SUBSCRIBE_ACCESSOR.equals(resourceMethod.getAccessor()) &&
                    fieldName.getValue().equals(removeEscapeCharacter(resourceMethod.getResourcePath()[0]))) {
                ArgumentHandler argumentHandler =
                        new ArgumentHandler(resourceMethod, context, fieldObject, responseGenerator, validation);
                return getResultObject(environment, service, resourceMethod.getName(), argumentHandler);
            }
        }
        return null;
    }

    private static Object getResultObject(Environment environment, BObject service, String methodName,
                                          ArgumentHandler argumentHandler) {
        Object[] args;
        try {
            args = argumentHandler.getArguments(environment);
            argumentHandler.validateInputConstraint(environment);
        } catch (ConstraintValidationException | IdTypeInputValidationException e) {
            return null;
        }
        return environment.yieldAndRun(() -> {
            try {
                return callResourceMethod(environment.getRuntime(), service, methodName, args);
            } catch (BError bError) {
                handleFailureAndExit(bError);
            }
            return null;
        });
    }

    private static Object callResourceMethod(Runtime runtime, BObject service, String methodName, Object[] args) {
        return runtime.callMethod(service, methodName, null, args);
    }

    public static Object executeQueryResource(Environment environment, BObject context, BObject service,
                                              ResourceMethodType resourceMethod, BObject fieldObject,
                                              BObject responseGenerator, boolean validation) {
        if (resourceMethod == null) {
            return null;
        }
        ArgumentHandler argumentHandler =
                new ArgumentHandler(resourceMethod, context, fieldObject, responseGenerator, validation);
        return getResultObject(environment, service, resourceMethod.getName(), argumentHandler);
    }

    public static Object executeMutationMethod(Environment environment, BObject context, BObject service,
                                               BObject fieldObject, BObject responseGenerator, boolean validation) {
        ServiceType serviceType = (ServiceType) TypeUtils.getType(service);
        String fieldName = fieldObject.getObjectValue(INTERNAL_NODE).getStringValue(NAME_FIELD).getValue();
        RemoteMethodType remoteMethod = getRemoteMethod(serviceType, fieldName);
        if (remoteMethod != null) {
            ArgumentHandler argumentHandler =
                    new ArgumentHandler(remoteMethod, context, fieldObject, responseGenerator, validation);
            return getResultObject(environment, service, remoteMethod.getName(), argumentHandler);
        }
        return null;
    }

    public static Object executeInterceptor(Environment environment, BObject interceptor, BObject field,
                                            BObject context) {
        ServiceType serviceType = (ServiceType) TypeUtils.getType(interceptor);
        RemoteMethodType remoteMethod = getRemoteMethod(serviceType, INTERCEPTOR_EXECUTE);
        if (remoteMethod == null) {
            return null;
        }
        return environment.yieldAndRun(() -> {
            Object[] arguments = getInterceptorArguments(context, field);
            try {
                return callResourceMethod(environment.getRuntime(), interceptor, remoteMethod.getName(), arguments);
            } catch (BError bError) {
                handleFailureAndExit(bError);
            }
            return null;
        });
    }

    public static Object getResourceMethod(BObject service, BArray path) {
        ServiceType serviceType = (ServiceType) TypeUtils.getType(service);
        List<String> pathList = getPathList(path);
        return getResourceMethod(serviceType, pathList, GET_ACCESSOR);
    }

    private static ResourceMethodType getResourceMethod(ServiceType serviceType, List<String> path, String accessor) {
        Map<List<String>, ResourceMethodType> resourceMethods =
                getServiceMethods(serviceType).resourceMethods.get(accessor);
        if (resourceMethods == null) {
            return null;
        }
        return resourceMethods.get(path);
    }

    /**
     * Collects the methods of a service type ahead of the first request. The methods of a service type do not change
     * once the service is attached, so the table is built when the service is started.
     *
     * @param serviceType the service type
     */
    public static void prepareServiceMethods(ServiceType serviceType) {
        getServiceMethods(serviceType);
    }

    private static ServiceMethods getServiceMethods(ServiceType serviceType) {
        TypeKey key = new TypeKey(serviceType);
        synchronized (SERVICE_METHODS) {
            ServiceMethods cached = SERVICE_METHODS.get(key);
            if (cached != null) {
                return cached;
            }
        }
        ServiceMethods methods = new ServiceMethods(serviceType);
        synchronized (SERVICE_METHODS) {
            ServiceMethods existing = SERVICE_METHODS.putIfAbsent(key, methods);
            return existing != null ? existing : methods;
        }
    }

    private static BString getResourceConfigIdentifier() {
        BString identifier = resourceConfigIdentifier;
        if (identifier == null) {
            identifier = StringUtils.fromString(getModule().toString() + COLON + RESOURCE_CONFIG);
            resourceConfigIdentifier = identifier;
        }
        return identifier;
    }

    /**
     * The key of a service type in the cache of its methods. Two keys are equal when they hold the same type
     * instance.
     *
     * @param type the service type
     */
    private record TypeKey(ServiceType type) {
        @Override
        public boolean equals(Object other) {
            return other instanceof TypeKey key && key.type == type;
        }

        @Override
        public int hashCode() {
            return System.identityHashCode(type);
        }
    }

    /**
     * The methods of a service type: the resource methods by accessor and resource path, and the names of all
     * methods. The methods of a type do not change, so they are read once.
     */
    private static final class ServiceMethods {
        private final Map<String, Map<List<String>, ResourceMethodType>> resourceMethods = new HashMap<>();
        private final Map<String, RemoteMethodType> remoteMethods = new HashMap<>();
        private final Set<String> methodNames = new HashSet<>();
        private final Map<String, ResourceMethodType> inlineMethods = new HashMap<>();
        // The inline mode of each inline field, as a frozen Ballerina map; null when the type has no inline field.
        private final BMap<BString, Object> inlineModes;

        private ServiceMethods(ServiceType serviceType) {
            for (ResourceMethodType resourceMethod : serviceType.getResourceMethods()) {
                String[] resourcePath = resourceMethod.getResourcePath();
                List<String> path = new ArrayList<>(resourcePath.length);
                for (String segment : resourcePath) {
                    path.add(removeEscapeCharacter(segment));
                }
                // The first method of a path is the one that a search through the methods in order finds.
                resourceMethods.computeIfAbsent(resourceMethod.getAccessor(), accessor -> new HashMap<>())
                        .putIfAbsent(path, resourceMethod);
            }
            for (RemoteMethodType remoteMethod : serviceType.getRemoteMethods()) {
                remoteMethods.putIfAbsent(remoteMethod.getName(), remoteMethod);
            }
            for (MethodType method : serviceType.getMethods()) {
                methodNames.add(method.getName());
            }
            Map<String, Long> modes = new HashMap<>();
            Map<List<String>, ResourceMethodType> getMethods = resourceMethods.getOrDefault(GET_ACCESSOR, Map.of());
            for (Map.Entry<List<String>, ResourceMethodType> entry : getMethods.entrySet()) {
                if (entry.getKey().size() != 1) {
                    continue;
                }
                String fieldName = entry.getKey().get(0);
                ResourceMethodType method = entry.getValue();
                if (!(method.getAnnotation(getResourceConfigIdentifier()) instanceof BMap<?, ?> config)
                        || !Boolean.TRUE.equals(config.get(INLINE_FIELD))) {
                    continue;
                }
                modes.put(fieldName, isDirect(fieldName, method, config) ? INLINE_DIRECT : INLINE);
                inlineMethods.put(fieldName, method);
            }
            inlineModes = modes.isEmpty() ? null : createInlineModes(modes);
        }

        private static BMap<BString, Object> createInlineModes(Map<String, Long> modes) {
            BMap<BString, Object> inlineModes = ValueCreator.createMapValue(
                    TypeCreator.createMapType(PredefinedTypes.TYPE_INT));
            modes.forEach((fieldName, mode) -> inlineModes.put(StringUtils.fromString(fieldName), mode));
            inlineModes.freezeDirect();
            return inlineModes;
        }

        // A resolver is called directly, without the field object, when nothing but the call itself needs it: no
        // arguments, field interceptors, field cache or prefetch method.
        private boolean isDirect(String fieldName, ResourceMethodType method, BMap<?, ?> config) {
            if (method.getParameters().length > 0 || config.containsKey(PREFETCH_METHOD_NAME_FIELD)
                    || config.containsKey(CACHE_CONFIG_FIELD)) {
                return false;
            }
            Object interceptors = config.get(INTERCEPTORS_FIELD);
            if (interceptors instanceof BArray array ? array.size() > 0 : interceptors != null) {
                return false;
            }
            return !methodNames.contains(getDefaultPrefetchMethodName(fieldName));
        }

        private static String getDefaultPrefetchMethodName(String fieldName) {
            if (fieldName.isEmpty() || fieldName.charAt(0) < 'a' || fieldName.charAt(0) > 'z') {
                return fieldName;
            }
            return DEFAULT_PREFETCH_METHOD_NAME_PREFIX + Character.toUpperCase(fieldName.charAt(0))
                    + fieldName.substring(1);
        }
    }

    private static List<String> getPathList(BArray pathArray) {
        List<String> result = new ArrayList<>();
        for (int i = 0; i < pathArray.size(); i++) {
            BString pathSegment = (BString) pathArray.get(i);
            result.add(pathSegment.getValue());
        }
        return result;
    }

    public static Object getMethod(BObject service, BString methodName) {
        ServiceType serviceType = (ServiceType) TypeUtils.getType(service);
        return getMethod(serviceType, methodName.getValue());
    }

    private static MethodType getMethod(ServiceType serviceType, String methodName) {
        for (MethodType serviceMethod : serviceType.getMethods()) {
            if (methodName.equals(serviceMethod.getName())) {
                return serviceMethod;
            }
        }
        return null;
    }

    private static RemoteMethodType getRemoteMethod(ServiceType serviceType, String methodName) {
        return getServiceMethods(serviceType).remoteMethods.get(methodName);
    }

    private static Object[] getInterceptorArguments(BObject context, BObject field) {
        Object[] args = new Object[2];
        args[0] = context;
        args[1] = field;
        return args;
    }

    public static BString getInterceptorName(BObject interceptor) {
        ServiceType serviceType = (ServiceType) TypeUtils.getType(interceptor);
        return StringUtils.fromString(serviceType.getName());
    }

    public static Object getResourceAnnotation(BObject service, BString operationType, BArray path,
                                               BString methodName) {
        ServiceType serviceType = (ServiceType) TypeUtils.getType(service);
        MethodType methodType;
        if (OPERATION_QUERY.equals(operationType.getValue())) {
            methodType = getResourceMethod(serviceType, getPathList(path), GET_ACCESSOR);
        } else if (OPERATION_SUBSCRIPTION.equals(operationType.getValue())) {
            methodType = getResourceMethod(serviceType, getPathList(path), SUBSCRIBE_ACCESSOR);
        } else {
            methodType = getRemoteMethod(serviceType, String.valueOf(methodName));
        }
        if (methodType != null) {
            return methodType.getAnnotation(getResourceConfigIdentifier());
        }
        return null;
    }

    public static boolean hasPrefetchMethod(BObject serviceObject, BString prefetchMethodName) {
        ServiceType serviceType = (ServiceType) serviceObject.getOriginalType();
        return getServiceMethods(serviceType).methodNames.contains(prefetchMethodName.getValue());
    }

    public static Object getInlineModes(BObject service) {
        ServiceType serviceType = (ServiceType) TypeUtils.getType(service);
        return getServiceMethods(serviceType).inlineModes;
    }

    public static Object executeInlineResolver(Environment environment, BObject service, BString fieldName) {
        ServiceType serviceType = (ServiceType) TypeUtils.getType(service);
        ResourceMethodType resourceMethod = getServiceMethods(serviceType).inlineMethods.get(fieldName.getValue());
        return environment.yieldAndRun(() -> {
            try {
                return callResourceMethod(environment.getRuntime(), service, resourceMethod.getName(), new Object[0]);
            } catch (BError bError) {
                handleFailureAndExit(bError);
            }
            return null;
        });
    }

    public static void executePrefetchMethod(Environment environment, BObject context, BObject service,
                                             MethodType resourceMethod, BObject fieldObject) {
        environment.yieldAndRun(() -> {
            ArgumentHandler argumentHandler = new ArgumentHandler(resourceMethod, context, fieldObject, null, false);
            try {
                Object[] arguments = argumentHandler.getArguments(environment);
                return callResourceMethod(environment.getRuntime(), service, resourceMethod.getName(), arguments);
            } catch (BError bError) {
                handleFailureAndExit(bError);
            } catch (IdTypeInputValidationException ignored) {
                // Ignored as this error is already added to the response
            }
            return null;
        });
    }

    public static boolean hasRecordReturnType(BObject serviceObject, BArray path) {
        ResourceMethodType resourceMethod = (ResourceMethodType) getResourceMethod(serviceObject, path);
        if (resourceMethod == null) {
            return false;
        }
        return isRecordReturnType(resourceMethod.getType().getReturnType());
    }

    static boolean isRecordReturnType(Type returnType) {
        if (returnType.getTag() == TypeTags.UNION_TAG) {
            for (Type memberType : ((UnionType) returnType).getMemberTypes()) {
                if (isRecordReturnType(memberType)) {
                    return true;
                }
            }
        } else if (returnType.getTag() == TypeTags.INTERSECTION_TAG) {
            Type effectiveType = TypeUtils.getReferredType(getEffectiveType((IntersectionType) returnType));
            return isRecordReturnType(effectiveType);
        } else if (returnType.getTag() == TypeTags.TYPE_REFERENCED_TYPE_TAG) {
            return isRecordReturnType(TypeUtils.getReferredType(returnType));
        }
        return returnType.getTag() == TypeTags.RECORD_TYPE_TAG;
    }

    public static HashMap<String, Object> getPropertiesToPropagate(Environment environment, BObject context) {
        HashMap<String, Object> properties = new HashMap<>();
        ObserverContext observerContext = (ObserverContext) context.getNativeData(KEY_OBSERVER_CONTEXT);
        if (observerContext == null) {
            observerContext = ObserveUtils.getObserverContextOfCurrentFrame(environment);
        }
        if (observerContext != null) {
            properties.put(KEY_OBSERVER_CONTEXT, observerContext);
        }
        return properties;
    }
}
