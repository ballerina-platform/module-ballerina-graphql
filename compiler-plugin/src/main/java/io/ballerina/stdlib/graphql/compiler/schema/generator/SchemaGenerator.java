/*
 * Copyright (c) 2022, WSO2 Inc. (http://www.wso2.org) All Rights Reserved.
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

package io.ballerina.stdlib.graphql.compiler.schema.generator;

import io.ballerina.compiler.api.SemanticModel;
import io.ballerina.compiler.api.symbols.Annotatable;
import io.ballerina.compiler.api.symbols.AnnotationSymbol;
import io.ballerina.compiler.api.symbols.ArrayTypeSymbol;
import io.ballerina.compiler.api.symbols.ClassSymbol;
import io.ballerina.compiler.api.symbols.ConstantSymbol;
import io.ballerina.compiler.api.symbols.EnumSymbol;
import io.ballerina.compiler.api.symbols.IntersectionTypeSymbol;
import io.ballerina.compiler.api.symbols.MapTypeSymbol;
import io.ballerina.compiler.api.symbols.MethodSymbol;
import io.ballerina.compiler.api.symbols.ObjectTypeSymbol;
import io.ballerina.compiler.api.symbols.ParameterKind;
import io.ballerina.compiler.api.symbols.ParameterSymbol;
import io.ballerina.compiler.api.symbols.Qualifier;
import io.ballerina.compiler.api.symbols.RecordFieldSymbol;
import io.ballerina.compiler.api.symbols.RecordTypeSymbol;
import io.ballerina.compiler.api.symbols.ResourceMethodSymbol;
import io.ballerina.compiler.api.symbols.ServiceDeclarationSymbol;
import io.ballerina.compiler.api.symbols.StreamTypeSymbol;
import io.ballerina.compiler.api.symbols.Symbol;
import io.ballerina.compiler.api.symbols.SymbolKind;
import io.ballerina.compiler.api.symbols.TableTypeSymbol;
import io.ballerina.compiler.api.symbols.TypeDefinitionSymbol;
import io.ballerina.compiler.api.symbols.TypeDescKind;
import io.ballerina.compiler.api.symbols.TypeReferenceTypeSymbol;
import io.ballerina.compiler.api.symbols.TypeSymbol;
import io.ballerina.compiler.api.symbols.UnionTypeSymbol;
import io.ballerina.compiler.api.symbols.resourcepath.PathSegmentList;
import io.ballerina.compiler.api.symbols.resourcepath.util.PathSegment;
import io.ballerina.compiler.syntax.tree.AnnotationNode;
import io.ballerina.compiler.syntax.tree.BasicLiteralNode;
import io.ballerina.compiler.syntax.tree.DefaultableParameterNode;
import io.ballerina.compiler.syntax.tree.ExpressionFunctionBodyNode;
import io.ballerina.compiler.syntax.tree.ExpressionNode;
import io.ballerina.compiler.syntax.tree.FieldAccessExpressionNode;
import io.ballerina.compiler.syntax.tree.FunctionDefinitionNode;
import io.ballerina.compiler.syntax.tree.IdentifierToken;
import io.ballerina.compiler.syntax.tree.ListConstructorExpressionNode;
import io.ballerina.compiler.syntax.tree.MappingConstructorExpressionNode;
import io.ballerina.compiler.syntax.tree.MappingFieldNode;
import io.ballerina.compiler.syntax.tree.ModulePartNode;
import io.ballerina.compiler.syntax.tree.Node;
import io.ballerina.compiler.syntax.tree.ObjectConstructorExpressionNode;
import io.ballerina.compiler.syntax.tree.RecordFieldWithDefaultValueNode;
import io.ballerina.compiler.syntax.tree.ServiceDeclarationNode;
import io.ballerina.compiler.syntax.tree.SimpleNameReferenceNode;
import io.ballerina.compiler.syntax.tree.SpecificFieldNode;
import io.ballerina.compiler.syntax.tree.SyntaxKind;
import io.ballerina.compiler.syntax.tree.TypeDefinitionNode;
import io.ballerina.projects.Document;
import io.ballerina.projects.DocumentId;
import io.ballerina.projects.Module;
import io.ballerina.projects.Project;
import io.ballerina.stdlib.graphql.commons.types.DefaultDirective;
import io.ballerina.stdlib.graphql.commons.types.Description;
import io.ballerina.stdlib.graphql.commons.types.Directive;
import io.ballerina.stdlib.graphql.commons.types.EnumValue;
import io.ballerina.stdlib.graphql.commons.types.Field;
import io.ballerina.stdlib.graphql.commons.types.InputValue;
import io.ballerina.stdlib.graphql.commons.types.ObjectKind;
import io.ballerina.stdlib.graphql.commons.types.Position;
import io.ballerina.stdlib.graphql.commons.types.ScalarType;
import io.ballerina.stdlib.graphql.commons.types.Schema;
import io.ballerina.stdlib.graphql.commons.types.Type;
import io.ballerina.stdlib.graphql.commons.types.TypeKind;
import io.ballerina.stdlib.graphql.commons.types.TypeName;
import io.ballerina.stdlib.graphql.commons.utils.KeyDirectivesArgumentHolder;
import io.ballerina.stdlib.graphql.commons.utils.Utils;
import io.ballerina.stdlib.graphql.compiler.FinderContext;
import io.ballerina.stdlib.graphql.compiler.service.InterfaceEntityFinder;

import java.util.ArrayList;
import java.util.Collection;
import java.util.Comparator;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.StringJoiner;
import java.util.stream.Collectors;

import static io.ballerina.stdlib.graphql.commons.utils.TypeUtils.removeEscapeCharacter;
import static io.ballerina.stdlib.graphql.compiler.Utils.getAccessor;
import static io.ballerina.stdlib.graphql.compiler.Utils.getDefaultableParameterNode;
import static io.ballerina.stdlib.graphql.compiler.Utils.getEffectiveType;
import static io.ballerina.stdlib.graphql.compiler.Utils.getEffectiveTypes;
import static io.ballerina.stdlib.graphql.compiler.Utils.getEntityAnnotationNode;
import static io.ballerina.stdlib.graphql.compiler.Utils.getEntityAnnotationSymbol;
import static io.ballerina.stdlib.graphql.compiler.Utils.getRecordFieldWithDefaultValueNode;
import static io.ballerina.stdlib.graphql.compiler.Utils.getRecordTypeDefinitionNode;
import static io.ballerina.stdlib.graphql.compiler.Utils.getStringValue;
import static io.ballerina.stdlib.graphql.compiler.Utils.getTypeInclusions;
import static io.ballerina.stdlib.graphql.compiler.Utils.isFileUploadParameter;
import static io.ballerina.stdlib.graphql.compiler.Utils.isFunctionDefinition;
import static io.ballerina.stdlib.graphql.compiler.Utils.isRemoteMethod;
import static io.ballerina.stdlib.graphql.compiler.Utils.isResourceMethod;
import static io.ballerina.stdlib.graphql.compiler.Utils.isValidGraphqlParameter;
import static io.ballerina.stdlib.graphql.compiler.schema.generator.GeneratorUtils.MAP_KEY_ARGUMENT_DESCRIPTION;
import static io.ballerina.stdlib.graphql.compiler.schema.generator.GeneratorUtils.MAP_KEY_ARGUMENT_NAME;
import static io.ballerina.stdlib.graphql.compiler.schema.generator.GeneratorUtils.getDeprecationReason;
import static io.ballerina.stdlib.graphql.compiler.schema.generator.GeneratorUtils.getDescription;
import static io.ballerina.stdlib.graphql.compiler.schema.generator.GeneratorUtils.getTypeName;
import static io.ballerina.stdlib.graphql.compiler.schema.generator.GeneratorUtils.getTypePosition;
import static io.ballerina.stdlib.graphql.compiler.schema.generator.GeneratorUtils.getWrapperType;
import static io.ballerina.stdlib.graphql.compiler.service.validator.ValidatorUtils.RESOURCE_FUNCTION_GET;

/**
 * Generates the GraphQL schema from a given, valid, Ballerina service.
 */
public class SchemaGenerator {

    private static final String IF_ARG_NAME = "if";
    private static final String ID_ANNOT_NAME = "ID";
    private static final String REASON_ARG_NAME = "reason";
    private static final String DEFAULT_VALUE = "\"\"";
    private static final String RESOLVE_REFERENCE = "resolveReference";
    private static final String SELF = "self";
    private static final String DEFAULT_PREFETCH_METHOD_NAME_PREFIX = "pre";
    private static final String KEY = "key";
    private static final String LIST_OPEN_BRACKET = "[";
    private static final String LIST_CLOSE_BRACKET = "]";
    private static final String INPUT_OBJECT_OPEN_BRACKET = "{";
    private static final String INPUT_OBJECT_CLOSE_BRACKET = "}";
    private static final String COMMA_SEPARATOR = ", ";
    private static final String COLON_SEPARATOR = " : ";

    private final Node serviceNode;
    private final InterfaceEntityFinder interfaceEntityFinder;
    private final Schema schema;
    private final SemanticModel semanticModel;
    private final FinderContext context;
    private final List<Type> visitedInterfaces;
    private final Project project;

    public SchemaGenerator(Node serviceNode, InterfaceEntityFinder interfaceEntityFinder, FinderContext context,
                           String description, boolean isSubgraph) {
        this.serviceNode = serviceNode;
        this.interfaceEntityFinder = interfaceEntityFinder;
        this.schema = new Schema(description, isSubgraph);
        this.semanticModel = context.semanticModel();
        this.visitedInterfaces = new ArrayList<>();
        this.project = context.project();
        this.context = context;
    }

    public Schema generate() {
        findRootTypes(this.serviceNode);
        findIntrospectionTypes();
        addEntityKeyDirectives();
        addEntityTypes();
        return this.schema;
    }

    private void addEntityKeyDirectives() {
        if (!this.schema.isSubgraph()) {
            return;
        }
        for (Map.Entry<String, Symbol> entry : this.interfaceEntityFinder.getEntities().entrySet()) {
            AnnotationSymbol entityAnnotationSymbol = getEntityAnnotationSymbol(entry.getValue());
            if (entityAnnotationSymbol == null) {
                continue;
            }
            AnnotationNode entityAnnotation = getEntityAnnotationNode(entityAnnotationSymbol, entry.getKey(),
                    this.context);
            if (entityAnnotation == null) {
                continue;
            }
            addKeyDirectiveArguments(entityAnnotation, entry.getKey());
        }
    }

    private void addKeyDirectiveArguments(AnnotationNode entityAnnotation, String entityName) {
        if (entityAnnotation.annotValue().isEmpty()) {
            return;
        }
        boolean isResolvable = false;
        ArrayList<String> keys = new ArrayList<>();
        for (MappingFieldNode fieldNode : entityAnnotation.annotValue().get().fields()) {
            if (fieldNode.kind() != SyntaxKind.SPECIFIC_FIELD) {
                continue;
            }
            SpecificFieldNode specificFieldNode = (SpecificFieldNode) fieldNode;
            Node fieldNameNode = specificFieldNode.fieldName();
            if (fieldNameNode.kind() != SyntaxKind.IDENTIFIER_TOKEN) {
                continue;
            }
            IdentifierToken fieldNameToken = (IdentifierToken) fieldNameNode;
            String fieldName = fieldNameToken.text().trim();
            if (fieldName.equals(KEY)) {
                keys = getEntityKeys(specificFieldNode);
            } else if (fieldName.equals(RESOLVE_REFERENCE)) {
                // noinspection OptionalGetWithoutIsPresent
                ExpressionNode expressionNode = specificFieldNode.valueExpr().get();
                isResolvable = expressionNode.kind() != SyntaxKind.NIL_LITERAL;
            }
        }
        KeyDirectivesArgumentHolder arguments = new KeyDirectivesArgumentHolder(keys, isResolvable);
        this.schema.addEntityKeyDirectiveArguments(entityName, arguments);
    }

    private ArrayList<String> getEntityKeys(SpecificFieldNode specificFieldNode) {
        ArrayList<String> keys = new ArrayList<>();
        if (specificFieldNode.valueExpr().isEmpty()) {
            return keys;
        }
        ExpressionNode keyFieldExpression = specificFieldNode.valueExpr().get();
        if (keyFieldExpression.kind() == SyntaxKind.STRING_LITERAL) {
            keys.add(getStringValue((BasicLiteralNode) keyFieldExpression));
            return keys;
        }
        if (keyFieldExpression.kind() == SyntaxKind.LIST_CONSTRUCTOR) {
            for (Node expression : ((ListConstructorExpressionNode) keyFieldExpression).expressions()) {
                if (expression.kind() == SyntaxKind.STRING_LITERAL) {
                    keys.add(getStringValue((BasicLiteralNode) expression));
                }
            }
        }
        return keys;
    }

    private void addEntityTypes() {
        if (!this.schema.isSubgraph()) {
            return;
        }
        for (Map.Entry<String, Symbol> entry : this.interfaceEntityFinder.getEntities().entrySet()) {
            String entityName = entry.getKey();
            Symbol symbol = entry.getValue();
            if (symbol.kind() == SymbolKind.TYPE_DEFINITION) {
                this.schema.addEntity(getType(entityName, (TypeDefinitionSymbol) symbol));
            } else if (symbol.kind() == SymbolKind.CLASS) {
                this.schema.addEntity(getType(entityName, (ClassSymbol) symbol));
            }
        }
    }

    private void findIntrospectionTypes() {
        IntrospectionTypeCreator introspectionTypeCreator = new IntrospectionTypeCreator(this.schema);
        introspectionTypeCreator.addIntrospectionTypes();
        addDefaultDirectives();
    }

    private void findRootTypes(Node serviceNode) {
        Type queryType = addType(TypeName.QUERY);
        for (MethodSymbol methodSymbol : getMethods(serviceNode)) {
            if (isResourceMethod(methodSymbol)) {
                ResourceMethodSymbol resourceMethodSymbol = (ResourceMethodSymbol) methodSymbol;
                String accessor = getAccessor(resourceMethodSymbol);
                if (RESOURCE_FUNCTION_GET.equals(accessor)) {
                    queryType.addField(getField((resourceMethodSymbol)));
                } else {
                    Type subscriptionType = addType(TypeName.SUBSCRIPTION);
                    subscriptionType.addField(getField(resourceMethodSymbol));
                }
            } else if (isRemoteMethod(methodSymbol)) {
                Type mutationType = addType(TypeName.MUTATION);
                mutationType.addField(getField(methodSymbol));
            }
        }
        this.schema.setQueryType(queryType);
        if (this.schema.containsType(TypeName.MUTATION.getName())) {
            this.schema.setMutationType(this.schema.getType(TypeName.MUTATION.getName()));
        }
        if (this.schema.containsType(TypeName.SUBSCRIPTION.getName())) {
            this.schema.setSubscriptionType(this.schema.getType(TypeName.SUBSCRIPTION.getName()));
        }
    }

    private Collection<? extends MethodSymbol> getMethods(Node node) {
        if (node.kind() == SyntaxKind.SERVICE_DECLARATION) {
            return getMethods((ServiceDeclarationNode) node);
        }

        if (node.kind() == SyntaxKind.OBJECT_CONSTRUCTOR) {
            return getMethods((ObjectConstructorExpressionNode) node);
        }

        return new ArrayList<>();
    }

    private Collection<? extends MethodSymbol> getMethods(
            ObjectConstructorExpressionNode objectConstructorExpressionNode) {
        // noinspection OptionalGetWithoutIsPresent
        return objectConstructorExpressionNode.members().stream()
                .filter(member -> isFunctionDefinition(member) && semanticModel.symbol(member)
                        .isPresent()).map(methodNode -> (MethodSymbol) semanticModel.symbol(methodNode).get())
                .collect(Collectors.toList());
    }

    private Collection<? extends MethodSymbol> getMethods(ServiceDeclarationNode serviceDeclarationNode) {
        // ServiceDeclarationSymbol already validated. Therefore, no need to check isEmpty().
        // noinspection OptionalGetWithoutIsPresent
        ServiceDeclarationSymbol serviceDeclarationSymbol = (ServiceDeclarationSymbol) semanticModel
                .symbol(serviceDeclarationNode).get();
        return serviceDeclarationSymbol.methods().values();
    }

    private Field getField(ResourceMethodSymbol methodSymbol) {
        return getField(methodSymbol, ((PathSegmentList) methodSymbol.resourcePath()).list());
    }

    private Field getField(ResourceMethodSymbol methodSymbol, List<PathSegment> list) {
        if (list.size() == 1) {
            boolean isDeprecated = methodSymbol.deprecated();
            String deprecationReason = getDeprecationReason(methodSymbol, isDeprecated);
            Type fieldType = getType(methodSymbol);
            Position position = getTypePosition(methodSymbol.getLocation(), methodSymbol, this.project);
            Field field = new Field(list.get(0).signature(), getDescription(methodSymbol), fieldType, isDeprecated,
                    deprecationReason, position);
            addArgs(field, methodSymbol);
            return field;
        } else {
            PathSegment pathSegment = list.get(0);
            Type type = getType(methodSymbol, pathSegment, list);
            return new Field(pathSegment.signature(), getWrapperType(type, TypeKind.NON_NULL));
        }
    }

    private Type getType(ResourceMethodSymbol methodSymbol, PathSegment pathSegment, List<PathSegment> list) {
        Type type = addType(pathSegment.signature(), TypeKind.OBJECT, Description.GENERATED_TYPE.getDescription());
        List<PathSegment> remainingPathList = list.subList(1, list.size());
        type.addField(getField(methodSymbol, remainingPathList));
        return type;
    }

    private Field getField(MethodSymbol methodSymbol) {
        boolean isDeprecated = methodSymbol.deprecated();
        String deprecationReason = getDeprecationReason(methodSymbol, isDeprecated);
        if (methodSymbol.getName().isEmpty()) {
            return null;
        }
        Type fieldType = getType(methodSymbol);
        Position position = getTypePosition(methodSymbol.getLocation(), methodSymbol, this.project);
        Field field = new Field(methodSymbol.getName().get(), getDescription(methodSymbol), fieldType, isDeprecated,
                deprecationReason, position);
        addArgs(field, methodSymbol);
        return field;
    }

    private void addArgs(Field field, MethodSymbol methodSymbol) {
        if (methodSymbol.typeDescriptor().params().isEmpty()) {
            return;
        }
        for (ParameterSymbol parameterSymbol : methodSymbol.typeDescriptor().params().get()) {
            if (isValidGraphqlParameter(parameterSymbol.typeDescriptor()) || parameterSymbol.getName().isEmpty()) {
                continue;
            }
            String parameterName = parameterSymbol.getName().get();
            String description = getParameterDescription(parameterName, methodSymbol);
            field.addArg(getArg(parameterName, description, parameterSymbol, methodSymbol));
        }
    }

    private InputValue getArg(String parameterName, String description, ParameterSymbol parameterSymbol,
                              MethodSymbol methodSymbol) {
        Type type = getInputTypeForID(parameterSymbol);
        if (type == null) {
            type = getInputFieldType(parameterSymbol.typeDescriptor());
        }
        String defaultValue = getDefaultValue(methodSymbol, parameterSymbol);
        return new InputValue(parameterName, type, description, defaultValue);
    }

    private Type getInputTypeForID(ParameterSymbol parameterSymbol) {
        List<AnnotationSymbol> annotationSymbols = parameterSymbol.annotations();
        if (annotationSymbols.isEmpty()) {
            return null;
        }
        for (AnnotationSymbol annotationSymbol : annotationSymbols) {
            if (annotationSymbol.getName().isPresent() && annotationSymbol.getName().get().equals(ID_ANNOT_NAME)) {
                return getTypeForID(parameterSymbol.typeDescriptor());
            }
        }
        return null;
    }

    private Type getType(MethodSymbol methodSymbol) {
        if (methodSymbol.typeDescriptor().returnTypeDescriptor().isEmpty()) {
            return null;
        }
        TypeSymbol typeSymbol = methodSymbol.typeDescriptor().returnTypeDescriptor().get();
        if (methodSymbol.typeDescriptor().returnTypeAnnotations().isPresent() &&
                isIdAnnotation(methodSymbol.typeDescriptor().returnTypeAnnotations().get())) {
            return getTypeForID(methodSymbol.typeDescriptor().returnTypeDescriptor().get());
        }
        return getFieldType(typeSymbol);
    }

    private boolean isIdAnnotation(Annotatable annotatable) {
        List<AnnotationSymbol> annotationSymbols = annotatable.annotations();
        for (AnnotationSymbol annotationSymbol : annotationSymbols) {
            if (annotationSymbol.getName().isPresent() && annotationSymbol.getName().get().equals(ID_ANNOT_NAME)
                    && annotationSymbol.getModule().isPresent()
                    && Utils.isGraphqlModuleSymbol(annotationSymbol.getModule().get())) {
                return true;
            }
        }
        return false;
    }

    private Type getTypeForID(TypeSymbol typeSymbol) {
        if (typeSymbol.typeKind() == TypeDescKind.ARRAY) {
            return getTypeForIdArray(typeSymbol);
        } else if (typeSymbol.typeKind() == TypeDescKind.UNION) {
            for (TypeSymbol typeSymbolMember : ((UnionTypeSymbol) typeSymbol).memberTypeDescriptors()) {
                if (typeSymbolMember.typeKind() == TypeDescKind.ARRAY) {
                    Type memberType = getTypeForID(((ArrayTypeSymbol) typeSymbolMember).memberTypeDescriptor());
                    Type arrayType = getWrapperType(memberType, TypeKind.LIST);
                    arrayType = isNilable(typeSymbol) ? arrayType : getWrapperType(arrayType, TypeKind.NON_NULL);
                    return arrayType;
                }
            }
        }
        if (this.schema.containsType(ScalarType.ID.getName())) {
            Type type = this.schema.getType(ScalarType.ID.getName());
            return isNilable(typeSymbol) ? type : getWrapperType(type, TypeKind.NON_NULL);
        }
        Type type = addType(ScalarType.ID);
        return isNilable(typeSymbol) ? type : getWrapperType(type, TypeKind.NON_NULL);
    }

    private Type getTypeForIdArray(TypeSymbol typeSymbol) {
        Type memberType = getTypeForID(((ArrayTypeSymbol) typeSymbol).memberTypeDescriptor());
        Type arrayType = getWrapperType(memberType, TypeKind.LIST);
        arrayType = isNilable(typeSymbol) ? arrayType : getWrapperType(arrayType, TypeKind.NON_NULL);
        return arrayType;
    }

    private Type getType(TypeSymbol typeSymbol) {
        String typeName = getTypeName(typeSymbol);
        if (this.schema.containsType(typeName)) {
            return this.schema.getType(typeName);
        }
        switch (typeSymbol.typeKind()) {
            case STRING:
            case STRING_CHAR:
                return addType(ScalarType.STRING);
            case INT:
                return addType(ScalarType.INT);
            case FLOAT:
                return addType(ScalarType.FLOAT);
            case BOOLEAN:
                return addType(ScalarType.BOOLEAN);
            case DECIMAL:
                return addType(ScalarType.DECIMAL);
            case TYPE_REFERENCE:
                return getType((TypeReferenceTypeSymbol) typeSymbol, typeName);
            case ARRAY:
                return getType((ArrayTypeSymbol) typeSymbol);
            case UNION:
                return getType(typeName, null, null, (UnionTypeSymbol) typeSymbol);
            case INTERSECTION:
                return getType(null, null, null, null, (IntersectionTypeSymbol) typeSymbol);
            case STREAM:
                return getType(((StreamTypeSymbol) typeSymbol).typeParameter());
            case TABLE:
                return getType((TableTypeSymbol) typeSymbol);
        }
        return null;
    }

    private static boolean isNilable(TypeSymbol typeSymbol) {
        if (typeSymbol instanceof UnionTypeSymbol unionTypeSymbol) {
            return unionTypeSymbol.memberTypeDescriptors().stream().anyMatch(
                    memberType -> memberType.typeKind() == TypeDescKind.NIL);
        } else if (typeSymbol instanceof TypeReferenceTypeSymbol typeReferenceTypeSymbol) {
            return isNilable(typeReferenceTypeSymbol.typeDescriptor());
        }
        return false;
    }

    private Type addType(ScalarType scalarType) {
        return this.schema.addType(scalarType);
    }

    private Type addType(TypeName typeName) {
        return addType(typeName.getName(), TypeKind.OBJECT, null);
    }

    private Type addType(String name, TypeKind kind, String description) {
        return this.schema.addType(name, kind, description);
    }

    private Type addType(String name, TypeKind kind, String description, Position position) {
        return this.schema.addType(name, kind, description, position);
    }

    private Type addType(String name, TypeKind kind, String description, Position position, ObjectKind objectKind) {
        return this.schema.addType(name, kind, description, position, objectKind);
    }

    private Type getType(TypeReferenceTypeSymbol typeSymbol, String name) {
        if (typeSymbol.getName().isEmpty()) {
            return null;
        }
        Symbol definitionSymbol = typeSymbol.definition();
        if (definitionSymbol.kind() == SymbolKind.TYPE_DEFINITION) {
            return getType(name, (TypeDefinitionSymbol) definitionSymbol);
        } else if (definitionSymbol.kind() == SymbolKind.CLASS) {
            return getType(name, (ClassSymbol) definitionSymbol);
        } else if (definitionSymbol.kind() == SymbolKind.ENUM) {
            return getType(name, (EnumSymbol) definitionSymbol);
        }
        return null;
    }

    private Type getType(ArrayTypeSymbol arrayTypeSymbol) {
        TypeSymbol memberTypeSymbol = arrayTypeSymbol.memberTypeDescriptor();
        return getWrapperType(getFieldType(memberTypeSymbol), TypeKind.LIST);
    }

    private Type getType(String name, TypeDefinitionSymbol typeDefinitionSymbol) {
        String description = getDescription(typeDefinitionSymbol);
        Map<String, String> parameterMap;
        if (typeDefinitionSymbol.documentation().isEmpty()) {
            parameterMap = new HashMap<>();
        } else {
            parameterMap = typeDefinitionSymbol.documentation().get().parameterMap();
        }
        if (typeDefinitionSymbol.typeDescriptor().typeKind() == TypeDescKind.RECORD) {
            Position position = getTypePosition(typeDefinitionSymbol.getLocation(), typeDefinitionSymbol, this.project);
            RecordTypeSymbol recordType = (RecordTypeSymbol) typeDefinitionSymbol.typeDescriptor();
            return getType(name, description, position, parameterMap, recordType);
        } else if (typeDefinitionSymbol.typeDescriptor().typeKind() == TypeDescKind.UNION) {
            Position position = getTypePosition(typeDefinitionSymbol.getLocation(), typeDefinitionSymbol, this.project);
            return getType(name, description, position, (UnionTypeSymbol) typeDefinitionSymbol.typeDescriptor());
        } else if (typeDefinitionSymbol.typeDescriptor().typeKind() == TypeDescKind.INTERSECTION) {
            IntersectionTypeSymbol intersectionType = (IntersectionTypeSymbol) typeDefinitionSymbol.typeDescriptor();
            Position position = getTypePosition(typeDefinitionSymbol.getLocation(), typeDefinitionSymbol, this.project);
            return getType(name, description, position, parameterMap, intersectionType);
        } else if (typeDefinitionSymbol.typeDescriptor().typeKind() == TypeDescKind.TABLE) {
            return getType((TableTypeSymbol) typeDefinitionSymbol.typeDescriptor());
        } else if (typeDefinitionSymbol.typeDescriptor().typeKind() == TypeDescKind.OBJECT) {
            ObjectTypeSymbol objectTypeSymbol = (ObjectTypeSymbol) typeDefinitionSymbol.typeDescriptor();
            Position position = getTypePosition(typeDefinitionSymbol.getLocation(), typeDefinitionSymbol, this.project);
            return getType(name, description, position, objectTypeSymbol);
        }
        return null;
    }

    private Type getType(String name, String description, Position position, ObjectTypeSymbol objectTypeSymbol) {
        Type objectType = addType(name, TypeKind.INTERFACE, description, position);
        getTypesFromInterface(name, objectType);

        for (MethodSymbol methodSymbol : objectTypeSymbol.methods().values()) {
            if (isResourceMethod(methodSymbol)) {
                objectType.addField(getField((ResourceMethodSymbol) methodSymbol));
            }
        }
        return objectType;
    }

    private Type getType(String name, ClassSymbol classSymbol) {
        String description = getDescription(classSymbol);
        Position position = getTypePosition(classSymbol.getLocation(), classSymbol, this.project);
        Type objectType = addType(name, TypeKind.OBJECT, description, position, ObjectKind.CLASS);

        for (MethodSymbol methodSymbol : classSymbol.methods().values()) {
            if (isResourceMethod(methodSymbol)) {
                Field field = getField((ResourceMethodSymbol) methodSymbol);
                if (isFieldGetter(classSymbol, (ResourceMethodSymbol) methodSymbol, field)) {
                    field.setFieldGetter();
                }
                objectType.addField(field);
            }
        }
        return objectType;
    }

    // A getter returns a field of its isolated object, read through `self` with field access only, so it does no
    // I/O. It has no parameters, annotations or default prefetch method, and returns a scalar or an enum.
    private boolean isFieldGetter(ClassSymbol classSymbol, ResourceMethodSymbol methodSymbol, Field field) {
        if (!classSymbol.qualifiers().contains(Qualifier.ISOLATED)
                || !RESOURCE_FUNCTION_GET.equals(getAccessor(methodSymbol))
                || ((PathSegmentList) methodSymbol.resourcePath()).list().size() != 1
                || !methodSymbol.annotations().isEmpty()
                || !methodSymbol.typeDescriptor().params().map(List::isEmpty).orElse(true)
                || methodSymbol.typeDescriptor().restParam().isPresent()
                || !isScalarOrEnum(field.getType())
                || classSymbol.methods().containsKey(getDefaultPrefetchMethodName(field.getName()))) {
            return false;
        }
        Optional<FunctionDefinitionNode> methodNode = getMethodNode(methodSymbol);
        if (methodNode.isEmpty() || methodNode.get().functionBody().kind() != SyntaxKind.EXPRESSION_FUNCTION_BODY) {
            return false;
        }
        ExpressionNode expression = ((ExpressionFunctionBodyNode) methodNode.get().functionBody()).expression();
        if (expression.kind() != SyntaxKind.FIELD_ACCESS) {
            return false;
        }
        while (expression.kind() == SyntaxKind.FIELD_ACCESS) {
            expression = ((FieldAccessExpressionNode) expression).expression();
        }
        return expression.kind() == SyntaxKind.SIMPLE_NAME_REFERENCE
                && SELF.equals(((SimpleNameReferenceNode) expression).name().text());
    }

    private static boolean isScalarOrEnum(Type type) {
        Type namedType = type;
        while (namedType.getKind() == TypeKind.NON_NULL || namedType.getKind() == TypeKind.LIST) {
            namedType = namedType.getOfType();
        }
        return namedType.getKind() == TypeKind.SCALAR || namedType.getKind() == TypeKind.ENUM;
    }

    private static String getDefaultPrefetchMethodName(String fieldName) {
        if (fieldName.isEmpty() || fieldName.charAt(0) < 'a' || fieldName.charAt(0) > 'z') {
            return fieldName;
        }
        return DEFAULT_PREFETCH_METHOD_NAME_PREFIX + Character.toUpperCase(fieldName.charAt(0))
                + fieldName.substring(1);
    }

    // Only a method of the current package has its source here.
    private Optional<FunctionDefinitionNode> getMethodNode(ResourceMethodSymbol methodSymbol) {
        if (methodSymbol.getLocation().isEmpty() || methodSymbol.getModule().isEmpty()) {
            return Optional.empty();
        }
        String orgName = methodSymbol.getModule().get().id().orgName();
        String moduleName = methodSymbol.getModule().get().id().moduleName();
        if (!this.project.currentPackage().packageOrg().value().equals(orgName)) {
            return Optional.empty();
        }
        String fileName = methodSymbol.getLocation().get().lineRange().fileName();
        for (Module module : this.project.currentPackage().modules()) {
            if (!module.descriptor().name().toString().equals(moduleName)) {
                continue;
            }
            List<DocumentId> documentIds = new ArrayList<>(module.documentIds());
            documentIds.addAll(module.testDocumentIds());
            for (DocumentId documentId : documentIds) {
                Document document = module.document(documentId);
                if (!document.name().equals(fileName)) {
                    continue;
                }
                ModulePartNode rootNode = document.syntaxTree().rootNode();
                Node node = rootNode.findNode(methodSymbol.getLocation().get().textRange());
                while (node != null && node.kind() != SyntaxKind.RESOURCE_ACCESSOR_DEFINITION) {
                    node = node.parent();
                }
                if (node != null) {
                    return Optional.of((FunctionDefinitionNode) node);
                }
            }
        }
        return Optional.empty();
    }

    private void getTypesFromInterface(String typeName, Type interfaceType) {
        // Implementations can only contain class symbols or object type definitions
        List<Symbol> implementations = this.interfaceEntityFinder.getImplementations(typeName);
        visitedInterfaces.add(interfaceType);
        for (Symbol implementation : implementations) {
            Type implementedType;
            // When adding an implementation, the name is already checked. Therefore, no need to check isEmpty().
            // noinspection OptionalGetWithoutIsPresent
            String implementationName = implementation.getName().get();
            if (implementation.kind() == SymbolKind.CLASS) {
                implementedType = getType(implementationName, (ClassSymbol) implementation);
            } else {
                TypeDefinitionSymbol typeDefinitionSymbol = (TypeDefinitionSymbol) implementation;
                String description = getDescription(typeDefinitionSymbol);
                ObjectTypeSymbol objectTypeSymbol = (ObjectTypeSymbol) typeDefinitionSymbol.typeDescriptor();
                Position position = getTypePosition(typeDefinitionSymbol.getLocation(), typeDefinitionSymbol,
                        this.project);
                implementedType = getType(implementationName, description, position, objectTypeSymbol);
            }

            interfaceType.addPossibleType(implementedType);
            addTransitiveImplementationsToInterface(interfaceType, implementedType);
            addSuperInterfacesToImplementation(implementedType);
        }
        visitedInterfaces.remove(interfaceType);
    }

    private void addTransitiveImplementationsToInterface(Type interfaceType, Type implementedType) {
        if (implementedType.getPossibleTypes() == null) {
            return;
        }
        for (Type transitiveImplementation : implementedType.getPossibleTypes()) {
            interfaceType.addPossibleType(transitiveImplementation);
        }
    }

    private void addSuperInterfacesToImplementation(Type implementedType) {
        for (Type superInterface : visitedInterfaces) {
            implementedType.addInterface(superInterface);
        }
    }

    private Type getType(String name, EnumSymbol enumSymbol) {
        String description = getDescription(enumSymbol);
        Position position = getTypePosition(enumSymbol.getLocation(), enumSymbol, this.project);
        Type enumType = addType(name, TypeKind.ENUM, description, position);
        List<ConstantSymbol> members = new ArrayList<>(enumSymbol.members());
        members.sort(Comparator.comparingInt(
                (ConstantSymbol member) -> member.getLocation().get().lineRange().startLine().line())
                .thenComparingInt(member -> member.getLocation().get().lineRange().startLine().offset()));
        for (ConstantSymbol enumMember : members) {
            addEnumValueToType(enumType, enumMember);
        }
        return enumType;
    }

    private Type getType(String name, String description, Position position, Map<String, String> fieldMap,
                         RecordTypeSymbol recordTypeSymbol) {
        Type objectType = addType(name, TypeKind.OBJECT, description, position, ObjectKind.RECORD);
        for (RecordFieldSymbol recordFieldSymbol : recordTypeSymbol.fieldDescriptors().values()) {
            if (recordFieldSymbol.getName().isEmpty()) {
                continue;
            }
            String fieldDescription = fieldMap.get(removeEscapeCharacter(recordFieldSymbol.getName().get()));
            objectType.addField(getField(recordFieldSymbol, fieldDescription));
        }
        return objectType;
    }

    private Field getField(RecordFieldSymbol recordFieldSymbol, String description) {
        boolean isId = false;
        if (recordFieldSymbol.getName().isEmpty()) {
            return null;
        }
        String name = recordFieldSymbol.getName().get();
        boolean isDeprecated = recordFieldSymbol.deprecated();
        String deprecationReason = getDeprecationReason(recordFieldSymbol, isDeprecated);
        Field field = new Field(name, description, isDeprecated, deprecationReason);
        TypeSymbol typeSymbol = recordFieldSymbol.typeDescriptor();
        Type type = null;
        if (typeSymbol.typeKind() == TypeDescKind.MAP) {
            type = getType(((MapTypeSymbol) typeSymbol).typeParam());
            Type argType = getWrapperType(addType(ScalarType.STRING), TypeKind.NON_NULL);
            field.addArg(new InputValue(MAP_KEY_ARGUMENT_NAME, argType, MAP_KEY_ARGUMENT_DESCRIPTION, null));
        } else if (!recordFieldSymbol.annotations().isEmpty()) {
            for (AnnotationSymbol annotationSymbol : recordFieldSymbol.annotations()) {
                if (annotationSymbol.getName().isPresent() && annotationSymbol.getName().get().equals(ID_ANNOT_NAME)
                        && annotationSymbol.getModule().isPresent()
                        && Utils.isGraphqlModuleSymbol(annotationSymbol.getModule().get())) {
                    type = getTypeForID(recordFieldSymbol.typeDescriptor());
                    isId = true;
                    break;
                }
            }
            if (type == null) {
                type = getType(typeSymbol);
            }
        } else {
            type = getType(typeSymbol);
        }
        if (!isNilable(typeSymbol) && !recordFieldSymbol.isOptional() && !isId) {
            type = getWrapperType(type, TypeKind.NON_NULL);
        }
        field.setType(type);
        return field;
    }

    private Type getType(String name, String description, Position position, UnionTypeSymbol unionTypeSymbol) {
        List<TypeSymbol> effectiveTypes = getEffectiveTypes(unionTypeSymbol);
        if (effectiveTypes.size() == 1) {
            return getType(effectiveTypes.get(0));
        }

        String typeName = name == null ? getTypeName(effectiveTypes) : name;
        String typeDescription = description == null ? Description.GENERATED_UNION_TYPE.getDescription() : description;
        Type unionType = addType(typeName, TypeKind.UNION, typeDescription, position);

        for (TypeSymbol typeSymbol : effectiveTypes) {
            Type possibleType = getType(typeSymbol);
            String memberTypeName = getTypeName(typeSymbol);
            if (memberTypeName == null) {
                continue;
            }
            unionType.addPossibleType(possibleType);
        }
        return unionType;
    }

    private Type getType(String name, String description, Position position, Map<String, String> parameterMap,
                         IntersectionTypeSymbol intersectionTypeSymbol) {
        TypeSymbol effectiveType = getEffectiveType(intersectionTypeSymbol);
        if (name == null) {
            return getType(effectiveType);
        } else {
            if (parameterMap == null) {
                parameterMap = new HashMap<>();
            }
            return getType(name, description, position, parameterMap, (RecordTypeSymbol) effectiveType);
        }
    }

    private Type getType(TableTypeSymbol tableTypeSymbol) {
        TypeSymbol typeSymbol = tableTypeSymbol.rowTypeParameter();
        Type type = getType(typeSymbol);
        return getWrapperType(getWrapperType(type, TypeKind.NON_NULL), TypeKind.LIST);
    }

    private static String getParameterDescription(String parameterName, MethodSymbol methodSymbol) {
        if (methodSymbol.documentation().isEmpty()) {
            return null;
        }
        return methodSymbol.documentation().get().parameterMap().get(parameterName);
    }

    private Type getInputType(TypeSymbol typeSymbol) {
        String typeName = getTypeName(typeSymbol);
        if (this.schema.containsType(typeName)) {
            return this.schema.getType(typeName);
        }
        switch (typeSymbol.typeKind()) {
            case STRING:
            case STRING_CHAR:
                return addType(ScalarType.STRING);
            case INT:
                return addType(ScalarType.INT);
            case FLOAT:
                return addType(ScalarType.FLOAT);
            case BOOLEAN:
                return addType(ScalarType.BOOLEAN);
            case DECIMAL:
                return addType(ScalarType.DECIMAL);
            case TYPE_REFERENCE:
                return getInputType((TypeReferenceTypeSymbol) typeSymbol, typeName);
            case ARRAY:
                return getInputType((ArrayTypeSymbol) typeSymbol);
            case UNION:
                return getInputType((UnionTypeSymbol) typeSymbol);
            case INTERSECTION:
                return getInputType(null, null, (IntersectionTypeSymbol) typeSymbol, null);
        }
        return null;
    }

    private Type getInputType(TypeReferenceTypeSymbol typeReferenceTypeSymbol, String typeName) {
        if (isFileUploadParameter(typeReferenceTypeSymbol)) {
            return addType(ScalarType.UPLOAD);
        }
        if (typeReferenceTypeSymbol.getName().isEmpty()) {
            return null;
        }
        Symbol definitionSymbol = typeReferenceTypeSymbol.definition();
        if (definitionSymbol.kind() == SymbolKind.TYPE_DEFINITION) {
            return getInputType(typeName, (TypeDefinitionSymbol) definitionSymbol);
        } else if (definitionSymbol.kind() == SymbolKind.ENUM) {
            return getType(typeName, (EnumSymbol) definitionSymbol);
        }
        return null;
    }

    private Type getInputType(ArrayTypeSymbol arrayTypeSymbol) {
        TypeSymbol memberTypeSymbol = arrayTypeSymbol.memberTypeDescriptor();
        return getWrapperType(getInputFieldType(memberTypeSymbol), TypeKind.LIST);
    }

    private Type getInputType(String typeName, TypeDefinitionSymbol typeDefinitionSymbol) {
        TypeSymbol typeDescriptor = typeDefinitionSymbol.typeDescriptor();
        String description = getDescription(typeDefinitionSymbol);
        Position position = getTypePosition(typeDefinitionSymbol.getLocation(), typeDefinitionSymbol, this.project);
        switch (typeDescriptor.typeKind()) {
            case RECORD:
                return getInputType(typeName, description, (RecordTypeSymbol) typeDescriptor, position);
            case UNION:
                return getInputType((UnionTypeSymbol) typeDescriptor);
            case INTERSECTION:
                return getInputType(typeName, description, (IntersectionTypeSymbol) typeDescriptor, position);
            default:
                return null;
        }
    }

    private Type getInputType(String name, String description, RecordTypeSymbol recordTypeSymbol, Position position) {
        Type objectType = addType(name, TypeKind.INPUT_OBJECT, description, position);
        for (RecordFieldSymbol recordFieldSymbol : recordTypeSymbol.fieldDescriptors().values()) {
            objectType.addInputField(getInputField(recordFieldSymbol, recordTypeSymbol, name));
        }
        return objectType;
    }

    private Type getInputType(UnionTypeSymbol unionTypeSymbol) {
        List<TypeSymbol> effectiveTypes = getEffectiveTypes(unionTypeSymbol);
        for (TypeSymbol typeSymbol : effectiveTypes) {
            return getInputType(typeSymbol);
        }
        return null;
    }

    private Type getInputType(String typeName, String description, IntersectionTypeSymbol intersectionTypeSymbol,
                              Position position) {
        TypeSymbol effectiveType = getEffectiveType(intersectionTypeSymbol);
        if (typeName == null) {
            return getInputType(effectiveType);
        } else {
            return getInputType(typeName, description, (RecordTypeSymbol) effectiveType, position);
        }
    }

    private InputValue getInputField(RecordFieldSymbol recordFieldSymbol, RecordTypeSymbol recordTypeSymbol,
                                     String typeName) {
        boolean isId = false;
        if (recordFieldSymbol.getName().isEmpty()) {
            return null;
        }
        String name = recordFieldSymbol.getName().get();
        String description = getDescription(recordFieldSymbol);
        Type type = null;
        for (AnnotationSymbol annotationSymbol : recordFieldSymbol.annotations()) {
            if (annotationSymbol.getName().isPresent() && annotationSymbol.getName().get().equals(ID_ANNOT_NAME)
                    && annotationSymbol.getModule().isPresent()
                    && Utils.isGraphqlModuleSymbol(annotationSymbol.getModule().get())) {
                type = getTypeForID(recordFieldSymbol.typeDescriptor());
                isId = true;
                break;
            }
        }
        if (type == null) {
            type = getInputType(recordFieldSymbol.typeDescriptor());
        }
        if (!isNilable(recordFieldSymbol.typeDescriptor()) && !recordFieldSymbol.isOptional() && !isId) {
            type = getWrapperType(type, TypeKind.NON_NULL);
        }
        String defaultValue = getDefaultValue(recordFieldSymbol, recordTypeSymbol, typeName);
        return new InputValue(name, type, description, defaultValue);
    }

    private void addEnumValueToType(Type type, ConstantSymbol enumMember) {
        if (enumMember.getName().isEmpty()) {
            return;
        }
        String memberDescription = getDescription(enumMember);
        String name = enumMember.getName().get();
        boolean isDeprecated = enumMember.deprecated();
        String deprecationReason = getDeprecationReason(enumMember, isDeprecated);
        EnumValue enumValue = new EnumValue(name, memberDescription, isDeprecated, deprecationReason);
        type.addEnumValue(enumValue);
    }

    private Type getFieldType(TypeSymbol typeSymbol) {
        Type type = getType(typeSymbol);
        if (isNilable(typeSymbol)) {
            return type;
        }
        return getWrapperType(type, TypeKind.NON_NULL);
    }

    private Type getInputFieldType(TypeSymbol typeSymbol) {
        Type type = getInputType(typeSymbol);
        if (isNilable(typeSymbol)) {
            return type;
        }
        return getWrapperType(type, TypeKind.NON_NULL);
    }

    private void addDefaultDirectives() {
        Directive include = new Directive(DefaultDirective.INCLUDE);
        include.addArg(getIfInputValue(Description.INCLUDE_IF));
        this.schema.addDirective(include);

        Directive skip = new Directive(DefaultDirective.SKIP);
        skip.addArg(getIfInputValue(Description.SKIP_IF));
        this.schema.addDirective(skip);

        Directive deprecated = new Directive(DefaultDirective.DEPRECATED);
        InputValue reason = new InputValue(REASON_ARG_NAME, addType(ScalarType.STRING),
                Description.DEPRECATED_REASON.getDescription(), null);
        deprecated.addArg(reason);
        this.schema.addDirective(deprecated);
    }

    private InputValue getIfInputValue(Description description) {
        Type type = getWrapperType(addType(ScalarType.BOOLEAN), TypeKind.NON_NULL);
        return new InputValue(IF_ARG_NAME, type, description.getDescription(), null);
    }

    private String getDefaultValue(RecordFieldSymbol recordFieldSymbol, RecordTypeSymbol recordTypeSymbol,
                                   String typeName) {
        if (recordFieldSymbol.hasDefaultValue()) {
            TypeDefinitionNode recordTypeDefNode = getRecordTypeDefinitionNode(recordTypeSymbol, typeName,
                    this.context);
            if (recordTypeDefNode == null) {
                return DEFAULT_VALUE;
            }
            // noinspection OptionalGetWithoutIsPresent
            RecordFieldWithDefaultValueNode defaultField = getRecordFieldWithDefaultValueNode(
                    recordFieldSymbol.getName().get(), recordTypeDefNode, this.semanticModel);
            if (defaultField == null) {
                return getDefaultValueFromTypeInclusions(getTypeInclusions(recordTypeSymbol), recordFieldSymbol);
            }
            return getDefaultValue(defaultField.expression());
        }
        return null;
    }

    private String getDefaultValueFromTypeInclusions(List<TypeSymbol> typeInclusions,
                                                     RecordFieldSymbol recordFieldSymbol) {
        ArrayList<TypeSymbol> recordTypeSymbols = new ArrayList<>(typeInclusions);
        while (!recordTypeSymbols.isEmpty()) {
            TypeSymbol includedTypeSymbol = recordTypeSymbols.remove(0);
            if (includedTypeSymbol.getName().isEmpty()) {
                continue;
            }
            RecordFieldWithDefaultValueNode defaultField = getRecordFieldFromIncludedType(recordFieldSymbol,
                    includedTypeSymbol);
            if (defaultField != null) {
                return getDefaultValue(defaultField.expression());
            }
            recordTypeSymbols.addAll(getTypeInclusions(includedTypeSymbol));
        }
        return DEFAULT_VALUE;
    }

    private RecordFieldWithDefaultValueNode getRecordFieldFromIncludedType(RecordFieldSymbol recordFieldSymbol,
                                                                           TypeSymbol includedTypeSymbol) {
        if (recordFieldSymbol.getName().isEmpty()) {
            return null;
        }
        if (includedTypeSymbol.typeKind() == TypeDescKind.TYPE_REFERENCE) {
            TypeSymbol descriptor = ((TypeReferenceTypeSymbol) includedTypeSymbol).typeDescriptor();
            if (descriptor.typeKind() == TypeDescKind.RECORD) {
                // noinspection OptionalGetWithoutIsPresent
                TypeDefinitionNode recordTypeDefNode = getRecordTypeDefinitionNode((RecordTypeSymbol) descriptor,
                        includedTypeSymbol.getName().get(),
                        this.context);
                if (recordTypeDefNode != null) {
                    return getRecordFieldWithDefaultValueNode(recordFieldSymbol.getName().get(), recordTypeDefNode,
                            this.semanticModel);
                }
            }
        }
        return null;
    }

    private String getDefaultValue(MethodSymbol methodSymbol, ParameterSymbol parameterSymbol) {
        if (parameterSymbol.paramKind() == ParameterKind.DEFAULTABLE) {
            DefaultableParameterNode parameterNode = getDefaultableParameterNode(methodSymbol, parameterSymbol,
                    this.context);
            return parameterNode == null ? DEFAULT_VALUE : getDefaultValue(parameterNode.expression());
        }
        return null;
    }

    private String getDefaultValue(Node expression) {
        switch (expression.kind()) {
            case NIL_LITERAL:
                return null;
            case NUMERIC_LITERAL:
            case STRING_LITERAL:
            case BOOLEAN_LITERAL:
                return getDefaultValue(((BasicLiteralNode) expression));
            case MAPPING_CONSTRUCTOR:
                return getDefaultValue((MappingConstructorExpressionNode) expression);
            case LIST_CONSTRUCTOR:
                return getDefaultValue((ListConstructorExpressionNode) expression);
            case SIMPLE_NAME_REFERENCE:
                return getDefaultValue((SimpleNameReferenceNode) expression);
            default:
                return DEFAULT_VALUE;
        }
    }

    private String getDefaultValue(BasicLiteralNode expressionNode) {
        return expressionNode.literalToken().text();
    }

    private String getDefaultValue(MappingConstructorExpressionNode expressionNode) {
        StringJoiner joiner = new StringJoiner(COMMA_SEPARATOR, INPUT_OBJECT_OPEN_BRACKET, INPUT_OBJECT_CLOSE_BRACKET);
        for (Node field : expressionNode.fields()) {
            if (field.kind() == SyntaxKind.SPECIFIC_FIELD) {
                SpecificFieldNode specificFieldNode = (SpecificFieldNode) field;
                if (specificFieldNode.fieldName().kind() == SyntaxKind.IDENTIFIER_TOKEN) {
                    IdentifierToken identifierToken = (IdentifierToken) specificFieldNode.fieldName();
                    String value = specificFieldNode.valueExpr().isEmpty() ? DEFAULT_VALUE :
                            getDefaultValue(specificFieldNode.valueExpr().get());
                    joiner.add(identifierToken.text().trim() + COLON_SEPARATOR + value);
                }
            }
        }
        return joiner.toString();
    }

    private String getDefaultValue(ListConstructorExpressionNode expressionNode) {
        StringJoiner joiner = new StringJoiner(COMMA_SEPARATOR, LIST_OPEN_BRACKET, LIST_CLOSE_BRACKET);
        for (Node member : expressionNode.expressions()) {
            joiner.add(getDefaultValue(member));
        }
        return joiner.toString();
    }

    private String getDefaultValue(SimpleNameReferenceNode expressionNode) {
        if (this.semanticModel.symbol(expressionNode).isEmpty()) {
            return DEFAULT_VALUE;
        }
        Symbol defaultValueSymbol = this.semanticModel.symbol(expressionNode).get();
        if (defaultValueSymbol.kind() == SymbolKind.CONSTANT) {
            return ((ConstantSymbol) this.semanticModel.symbol(expressionNode).get()).constValue().toString();
        }
        if (defaultValueSymbol.kind() == SymbolKind.ENUM_MEMBER) {
            return expressionNode.name().text();
        }
        return DEFAULT_VALUE;
    }
}
