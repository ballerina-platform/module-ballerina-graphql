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

public class CharReader {
    private final string document;
    private final int length;
    private int index = 0;

    public isolated function init(string document) {
        self.document = document;
        self.length = document.length();
    }

    public isolated function peek(int into = 0) returns string:Char? {
        int position = self.index + into;
        if position >= self.length {
            return;
        }
        return self.document[position];
    }

    public isolated function read() returns string:Char? {
        if self.index >= self.length {
            return;
        }
        string:Char char = self.document[self.index];
        self.index += 1;
        return char;
    }
}
