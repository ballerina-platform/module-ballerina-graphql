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

type BookRow record {|
    string title;
    string? subtitle;
|};

enum Genre {
    FICTION,
    POETRY
}

isolated service class Author {
    private final string name;

    isolated function init(string name) {
        self.name = name;
    }

    isolated resource function get name() returns string => self.name;
}

isolated service class Book {
    private final int id;
    private final readonly & BookRow row;
    private final Genre genre;
    private final readonly & string[] tags;

    isolated function init(int id, BookRow row) {
        self.id = id;
        self.row = row.cloneReadOnly();
        self.genre = FICTION;
        self.tags = ["classic"];
    }

    isolated resource function get id() returns int => self.id;

    isolated resource function get title() returns string => self.row.title;

    isolated resource function get subtitle() returns string? => self.row.subtitle;

    isolated resource function get genre() returns Genre => self.genre;

    isolated resource function get tags() returns string[] => self.tags;

    isolated resource function get pages() returns int => self.id * 100;

    isolated resource function get upperTitle() returns string => self.row.title.toUpperAscii();

    isolated resource function get label() returns string {
        return self.row.title;
    }

    isolated resource function get code(int length) returns string => self.row.title.substring(0, length);

    @graphql:ResourceConfig {
        complexity: 2
    }
    isolated resource function get rating() returns int => self.id;

    isolated resource function get author() returns Author => new ("Frank Herbert");

    isolated resource function get details/title() returns string => self.row.title;

    isolated function preShelf(graphql:Context context) {
    }

    isolated resource function get shelf() returns int => self.id;
}

service class Draft {
    private string title = "Draft";

    resource function get title() returns string => self.title;
}

service /graphql on new graphql:Listener(9090) {
    resource function get book() returns Book => new (1, {title: "Dune", subtitle: ()});

    resource function get draft() returns Draft => new;

    resource function get greeting() returns string => "Hello";
}
