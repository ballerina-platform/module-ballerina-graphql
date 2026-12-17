// Copyright (c) 2024, WSO2 LLC. (http://www.wso2.org).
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
import graphql.parser;

import ballerina/cache;
import ballerina/test;

@test:Config {
    groups: ["server_cache"]
}
function testCacheUtils() returns error? {
    parser:FieldNode[] fields = check getFieldNodesFromDocumentFile("cache_utils");
    test:assertTrue(fields.length() == 1);
    Field 'field = getField(fields[0], Person, PersonQuery, ["person"], {maxAge: 10});
    test:assertTrue('field.isCacheEnabled());
    test:assertEquals('field.getCacheMaxAge(), 10d);
    test:assertEquals('field.getCacheKey(), "person.Jq9sXPlesvC6Q7cU5RPkZA==");
}

@test:Config {
    groups: ["server_cache"]
}
function testCacheConfigInferring() returns error? {
    parser:FieldNode[] fields = check getFieldNodesFromDocumentFile("cache_utils");
    test:assertTrue(fields.length() == 1);
    Field 'field = getField(fields[0], Person, PersonQuery, ["person"], {maxAge: 10});
    test:assertTrue('field.getSubfields() is Field[]);
    Field[] subfields = <Field[]>'field.getSubfields();
    string[] expectedCacheKey = ["person.name.11FxOYiYfpMxmANj4kGJzg==", "person.address.nj4v+q6cUjv3W/MbZdNQXg=="];
    foreach int i in 0 ..< subfields.length() {
        test:assertTrue(subfields[i].isCacheEnabled());
        test:assertEquals(subfields[i].getCacheMaxAge(), 10d);
        test:assertEquals(subfields[i].getCacheKey(), expectedCacheKey[i]);
        if subfields[i].getName() == "address" {
            Field[]? subSubfields = subfields[i].getSubfields();
            test:assertTrue(subSubfields is Field[]);
            test:assertEquals((<Field[]>subSubfields).length(), 1);
            Field subSubfield = (<Field[]>subSubfields)[0];
            test:assertTrue(subSubfield.isCacheEnabled());
            test:assertEquals(subSubfield.getCacheMaxAge(), 10d);
            test:assertEquals(subSubfield.getCacheKey(), string `person.address.city.11FxOYiYfpMxmANj4kGJzg==`);
        }
    }
}

@test:Config {
    groups: ["server_cache"]
}
function testSubfieldCacheKeysIgnoreAliases() returns error? {
    parser:FieldNode[] fields = check getFieldNodesFromDocumentFile("cache_utils");
    Field 'field = getField(fields[0], Person, PersonQuery, ["aliasedPerson"], {maxAge: 10}, ["person"]);
    Field[] subfields = <Field[]>'field.getSubfields();
    string[] expectedCacheKey = ["person.name.11FxOYiYfpMxmANj4kGJzg==", "person.address.nj4v+q6cUjv3W/MbZdNQXg=="];
    test:assertEquals(subfields.length(), expectedCacheKey.length());
    foreach int i in 0 ..< subfields.length() {
        test:assertEquals(subfields[i].getCacheKey(), expectedCacheKey[i]);
        test:assertEquals(subfields[i].getPath()[0], "aliasedPerson");
    }
}

@test:Config {
    groups: ["document_cache"],
    dataProvider: dataProviderDocumentCacheUtils
}
function testDocumentCacheUtils(string resourceDocName, string standardizeDocName) returns error? {
    string document = check getGraphqlDocumentFromFile(resourceDocName);
    string standardizeDocument = getStandardizeDocument(document);
    string expectedStandardizedDocument = check getGraphqlDocumentFromFile(standardizeDocName);
    test:assertEquals(standardizeDocument, expectedStandardizedDocument);
}

function dataProviderDocumentCacheUtils() returns (string[][]) {
    return [
        ["cache_utils", "cache_utils_standardize"],
        ["fragments_with_multiple_cycles", "fragments_with_multiple_cycles_standardize"],
        ["intersection_types", "intersection_types_standardize"],
        ["introspection_for_person_and_greet", "introspection_for_person_and_greet_standardize"],
        ["document_with_comments", "document_with_comments_standardize"],
        ["input_object_include_fields_with_variables", "input_object_include_fields_with_variables_standardize"],
        ["block_string", "block_string_standardize"]
    ];
}

@test:Config {
    groups: ["document_cache"]
}
function testDocumentCacheUtilsWithLineTerminators() returns error? {
    string document = "query { person { name \r age \r\n address \n { number \r\n street}} }";
    string standardizeDocument = getStandardizeDocument(document);
    string expectedStandardizedDocument = "query{person{name,age,address{number,street}}}";
    test:assertEquals(standardizeDocument, expectedStandardizedDocument);
}

@test:Config {
    groups: ["document_cache"],
    dataProvider: dataProviderDocumentCacheUtilsWithAdjacentTokens
}
function testDocumentCacheUtilsWithAdjacentTokens(string document, string expectedStandardizedDocument) {
    test:assertEquals(getStandardizeDocument(document), expectedStandardizedDocument);
}

function dataProviderDocumentCacheUtilsWithAdjacentTokens() returns string[][] {
    return [
        ["{ thing { a b c } }", "{thing{a,b,c}}"],
        ["{ thing { a bc } }", "{thing{a,bc}}"],
        ["{ books(ids: [1 2]) { id } }", "{books(ids:[1,2]){id}}"],
        ["{ books(ids: [12]) { id } }", "{books(ids:[12]){id}}"],
        ["{ # \"x\"\n joined(first: \"p\", second: \"q\") }", "{joined(first:\"p\"second:\"q\")}"],
        ["{ joined(first: \"x\", second: \"p\") }", "{joined(first:\"x\"second:\"p\")}"],
        ["{ names(values: [\"\" \"x\" \"\" \"\"]) }", "{names(values:[\"\",\"x\",\"\",\"\"])}"],
        ["{ names(values: [\"\"\"x\"\"\" \"\"]) }", "{names(values:[\"\"\"x\"\"\",\"\"])}"],
        ["{ joined(first: \"p\nq\") }", "{joined(first:\"p\nq\")}"],
        ["{ joined(first: \"a\\\"b\" , second: \"x\") }", "{joined(first:\"a\\\"b\"second:\"x\")}"],
        [
            "{ joined(first: \"\"\"a\\\"\"\" b\"\"\" , second: \"x\") }",
            "{joined(first:\"\"\"a\\\"\"\" b\"\"\"second:\"x\")}"
        ]
    ];
}

@test:Config {
    groups: ["document_cache"],
    dataProvider: dataProviderEquivalentDocuments
}
function testEquivalentDocumentsHaveSameCacheKey(string first, string second) {
    test:assertEquals(generateDocumentCacheKey(first), generateDocumentCacheKey(second));
}

function dataProviderEquivalentDocuments() returns string[][] {
    return [
        ["{ a b c }", "{a,b,c}"],
        ["{ a(x: [1 -2]) }", "{ a(x: [1,\n-2]) }"],
        ["{ a { x } b }", "{ a { x }b }"],
        ["{ a { x } b }", "{a{x}b}"],
        ["{ books(ids: [1] first: 2) }", "{ books(ids: [1]first: 2) }"],
        ["{ a(x: \"p\" y: 1) }", "{ a(x: \"p\"y: 1) }"],
        ["{ a b c }", "{a\tb\nc}"],
        ["{ a b c }", "{ a , , b ,\r\n c , }"],
        ["{ a b c }", "{ a # note, \"x\" #\n b # another\r c }"],
        ["{ a b }", "{ a b } # trailing comment"],
        ["{ a b }", "# leading comment\n{ a b }"],
        ["{ a(x: \"p q\") }", "{ a ( x : \"p q\" ) }"],
        ["{ a(x: [1 2]) }", "{ a(x: [1, 2]) }"],
        ["{ a(x: \"#c, d\") }", "{\n  a(x: \"#c, d\") # real comment\n}"],
        ["{ a(x: \"\"\"b  # c, d\"\"\") }", "{\n a(x:\"\"\"b  # c, d\"\"\")\n}"],
        ["query Q($id: Int!) { book(id: $id) { id } }", "query Q ( $id : Int! ) { book ( id : $id ) { id } }"]
    ];
}

@test:Config {
    groups: ["document_cache"],
    dataProvider: dataProviderDifferentDocuments
}
function testDifferentDocumentsHaveDifferentCacheKeys(string first, string second) {
    test:assertNotEquals(generateDocumentCacheKey(first), generateDocumentCacheKey(second));
}

function dataProviderDifferentDocuments() returns string[][] {
    return [
        ["{ a b }", "{ ab }"],
        ["{ a(x: [1 2]) }", "{ a(x: [12]) }"],
        ["{ a(x: [1 -2]) }", "{ a(x: [1-2]) }"],
        ["{ a(x: \"p q\") }", "{ a(x: \"pq\") }"],
        ["{ a(x: \"p  q\") }", "{ a(x: \"p q\") }"],
        ["{ a(x: \"p,q\") }", "{ a(x: \"pq\") }"],
        ["{ a(x: \"p,q\") }", "{ a(x: \"p, q\") }"],
        ["{ a(x: \"#p\") }", "{ a(x: \"\") }"],
        ["{ a(x: \"p #q\") }", "{ a(x: \"p \") }"],
        ["{ a(x: \"p\") }", "{ a(x: \"q\") }"],
        ["{ a(x: \"-STRING-\") }", "{ a(x: \"\") }"],
        ["{ a(x: \"-STRING-1\") }", "{ a(x: \"-STRING-2\") }"],
        ["{ a(x: \"a\", y: \"b\") }", "{ a(x: \"a, y: \", y: \"b\") }"],
        ["{ a(x: \"\") b }", "{ a(x: \"\" b) }"],
        ["{ a(x: \"\"\"p q\"\"\") }", "{ a(x: \"\"\"p  q\"\"\") }"],
        ["{ a(x: \"\"\"p\"\"\") }", "{ a(x: \"p\") }"],
        ["{ a(x: \"\"\"p\\\"\"\" q\"\"\") }", "{ a(x: \"\"\"p\"\"\" q\"\"\"\") }"],
        ["{ a(x: \"p\\\"q\") }", "{ a(x: \"p\\\" q\") }"],
        ["{ a(x: \"p\\\\\") b }", "{ a(x: \"p\\\\\" b) }"],
        ["{ a(x: \"p\") }", "{ a(x: \"P\") }"],
        ["{ a b }", "{ b a }"]
    ];
}

@test:Config {
    groups: ["document_cache"]
}
function testDistinctDocumentsTakeOneCacheEntryEach() returns error? {
    int count = 8;
    cache:Cache? documentCache = initDocumentCacheTable({enabled: true, maxSize: count});
    cache:Cache cache = <cache:Cache>documentCache;
    foreach int i in 0 ..< count {
        foreach string document in [string `{ field${i} }`, string `{  field${i}  # comment${i}
        }`, string `{,field${i},}`] {
            string key = generateDocumentCacheKey(document);
            if !cache.hasKey(key) {
                check cache.put(key, i);
            }
        }
    }
    test:assertEquals(cache.size(), count);
    foreach int i in 0 ..< count {
        test:assertEquals(check cache.get(generateDocumentCacheKey(string `{field${i}}`)), i);
    }
}

@test:Config {
    groups: ["document_cache", "unit"]
}
isolated function testDocumentCacheKeyHasFixedLength() {
    string small = "{ a }";
    string large = "{ " + string:'join(" ", ...from int i in 0 ..< 20000 select string `field${i}`) + " }";
    test:assertEquals(generateDocumentCacheKey(small).length(), 43);
    test:assertEquals(generateDocumentCacheKey(large).length(), 43);
}
