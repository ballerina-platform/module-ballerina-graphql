// Copyright (c) 2026, WSO2 LLC. (http://www.wso2.org).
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

import ballerina/test;

@test:Config {
    groups: ["dataloader", "unit"]
}
function testGetDefaultPrefetchMethodName() {
    test:assertEquals(getDefaultPrefetchMethodName("books"), "preBooks");
    test:assertEquals(getDefaultPrefetchMethodName("a"), "preA");
    test:assertEquals(getDefaultPrefetchMethodName("z"), "preZ");
    test:assertEquals(getDefaultPrefetchMethodName("authorName"), "preAuthorName");
}

@test:Config {
    groups: ["dataloader", "unit"]
}
function testGetDefaultPrefetchMethodNameWithoutLowercaseFirstLetter() {
    test:assertEquals(getDefaultPrefetchMethodName(""), "");
    test:assertEquals(getDefaultPrefetchMethodName("Books"), "Books");
    test:assertEquals(getDefaultPrefetchMethodName("_books"), "_books");
    test:assertEquals(getDefaultPrefetchMethodName("1books"), "1books");
}
