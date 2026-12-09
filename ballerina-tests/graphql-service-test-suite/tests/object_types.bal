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

import ballerina/graphql;
import ballerina/lang.runtime;

public type PeopleService StudentService|TeacherService;

public type SearchResult Lift|Trail;

public isolated service class Name {
    isolated resource function get first() returns string {
        return "Sherlock";
    }

    isolated resource function get last() returns string {
        return "Holmes";
    }

    isolated resource function get surname() returns string|error {
        return error("No surname found");
    }
}

public isolated service class Profile {
    isolated resource function get name() returns Name {
        return new;
    }
}

public isolated service class GeneralGreeting {
    isolated resource function get generalGreeting() returns string {
        return "Hello, world";
    }
}

public distinct isolated service class HierarchicalName {
    isolated resource function get name/first() returns string {
        return "Sherlock";
    }

    isolated resource function get name/last() returns string {
        return "Holmes";
    }
}

public distinct isolated service class Lift {
    private final readonly & LiftRecord lift;

    isolated function init(LiftRecord lift) {
        self.lift = lift.cloneReadOnly();
    }

    isolated resource function get id() returns string {
        return self.lift.id;
    }

    isolated resource function get name() returns string {
        return self.lift.name;
    }

    isolated resource function get status() returns string {
        return self.lift.status;
    }

    isolated resource function get capacity() returns int {
        return self.lift.capacity;
    }

    isolated resource function get night() returns boolean {
        return self.lift.night;
    }

    isolated resource function get elevationgain() returns int {
        return self.lift.elevationgain;
    }

    isolated resource function get trailAccess() returns Trail[] {
        LiftRecord[] lifts = [self.lift];
        EdgeRecord[] edges = from var edge in edgeTable
            join var lift in lifts on edge.liftId equals lift.id
            select edge;
        TrailRecord[] trails = from var trail in trailTable
            join var edge in edges on trail.id equals edge.trailId
            select trail;
        return trails.map(trailRecord => new Trail(trailRecord));
    }
}

public distinct isolated service class Trail {
    private final readonly & TrailRecord trail;

    isolated function init(TrailRecord trail) {
        self.trail = trail.cloneReadOnly();
    }

    isolated resource function get id() returns string {
        return self.trail.id;
    }

    isolated resource function get name() returns string {
        return self.trail.name;
    }

    isolated resource function get status() returns string {
        return self.trail.status;
    }

    isolated resource function get difficulty() returns string? {
        return self.trail.difficulty;
    }

    isolated resource function get groomed() returns boolean {
        return self.trail.groomed;
    }

    isolated resource function get trees() returns boolean {
        return self.trail.trees;
    }

    isolated resource function get night() returns boolean {
        return self.trail.night;
    }

    isolated resource function get accessByLifts() returns Lift[] {
        TrailRecord[] trails = [self.trail];
        EdgeRecord[] edges = from var edge in edgeTable
            join var trail in trails on edge.trailId equals trail.id
            select edge;
        LiftRecord[] lifts = from var lift in liftTable
            join var edge in edges on lift.id equals edge.liftId
            select lift;
        return lifts.map(liftRecord => new Lift(liftRecord));
    }
}

public distinct isolated service class StudentService {
    private final int id;
    private final string name;

    public isolated function init(int id, string name) {
        self.id = id;
        self.name = name;
    }

    isolated resource function get id() returns int {
        return self.id;
    }

    isolated resource function get name() returns string {
        return self.name;
    }
}

public distinct isolated service class TeacherService {
    private final int id;
    private string name;
    private string subject;

    public isolated function init(int id, string name, string subject) {
        self.id = id;
        self.name = name;
        self.subject = subject;
    }

    isolated resource function get id() returns int {
        return self.id;
    }

    isolated resource function get name() returns string {
        lock {
            return self.name;
        }
    }

    isolated function setName(string name) {
        lock {
            self.name = name;
        }
    }

    isolated resource function get subject() returns string {
        lock {
            return self.subject;
        }
    }

    isolated function setSubject(string subject) {
        lock {
            self.subject = subject;
        }
    }

    isolated resource function get holidays() returns Weekday[] {
        return [SATURDAY, SUNDAY];
    }

    isolated resource function get school() returns School {
        return new School("CHEM");
    }
}

public distinct isolated service class School {
    private string name;

    public isolated function init(string name) {
        self.name = name;
    }

    isolated resource function get name() returns string {
        lock {
            return self.name;
        }
    }

    # Get the opening days of the school.
    # + return - The set of the weekdays the school is open
    # # Deprecated
    # School is now online.
    @deprecated
    isolated resource function get openingDays() returns Weekday[] {
        return [MONDAY, TUESDAY, WEDNESDAY, THURSDAY, FRIDAY];
    }
}

public isolated service class Vehicle {
    private final string id;
    private final string name;
    private final int? registeredYear;

    isolated function init(string id, string name, int? registeredYear = ()) {
        self.id = id;
        self.name = name;
        self.registeredYear = registeredYear;
    }

    isolated resource function get id() returns string {
        return self.id;
    }

    isolated resource function get name() returns string {
        return self.name;
    }

    isolated resource function get country() returns string|error {
        return error("Country is not found");
    }

    isolated resource function get registeredYear() returns int?|error {
        int? registeredYear = self.registeredYear;
        if registeredYear == () {
            return error("Registered Year is Not Found");
        } else {
            return registeredYear;
        }
    }
}

public service class Product {
    private final string id;

    function init(string id) {
        self.id = id;
    }

    resource function get id() returns string {
        return self.id;
    }
}

public service class AccountDetails {
    final string name;
    final int createdYear;

    function init(string name, int createdYear) {
        self.name = name;
        self.createdYear = createdYear;
    }

    resource function get name() returns string {
        return self.name;
    }

    resource function get createdYear() returns int {
        return self.createdYear;
    }
}

distinct service class NestedField {
    resource function get multipleParams(
            int a = 1,
            float b = 2.0,
            decimal c = 1e-10,
            string d = "value",
            boolean e = true,
            int? f = DEFAULT_INT_VALUE,
            Sex g = MALE,
            InputObject h = {name: "name2", bmiHistory: [30.0, 29.0, 20.0d]},
            InputObject[] i = [
                {name: "name3", bmiHistory: [30.0, 29.0]},
                {name: "name4", bmiHistory: [2.9e1, 31.0]}
            ],
            @graphql:ID string[] j = ["id1"]) returns string? => ();
}

public isolated service class BankAccount {
    private final int id;

    isolated function init(int id) {
        self.id = id;
    }

    isolated resource function get id() returns int {
        return self.id;
    }

    isolated resource function get balance() returns decimal?|graphql:ServiceError {
        string message = "Balance is not available";
        return error graphql:ServiceError(message, message = message, extensions = {code: "UNAVAILABLE", retryable: true});
    }
}

public isolated service class CachedBook {
    private final int id;
    private final string title;

    isolated function init(int id, string title) {
        self.id = id;
        self.title = title;
    }

    isolated resource function get id() returns int => self.id;

    isolated resource function get title() returns string => self.title;

    isolated resource function get author() returns CachedBookAuthor => {name: string `Author ${self.id}`};
}

public type CachedBookAuthor record {|
    string name;
|};

public enum CachedShelf {
    FICTION,
    POETRY
}

public type CachedBookInput record {|
    int id;
    string title;
|};

public isolated service class InlineAuthor {
    private final int id;
    private final string name;

    isolated function init(int id, string name) {
        self.id = id;
        self.name = name;
    }

    @graphql:ResourceConfig {inline: true}
    isolated resource function get id() returns int => self.id;

    @graphql:ResourceConfig {inline: true}
    isolated resource function get name() returns string => self.name;
}

public isolated service class InlineBook {
    private final int id;
    private final string title;

    isolated function init(int id, string title) {
        self.id = id;
        self.title = title;
    }

    @graphql:ResourceConfig {inline: true}
    isolated resource function get id() returns int => self.id;

    @graphql:ResourceConfig {inline: true}
    isolated resource function get title() returns string => self.title;

    isolated resource function get pages() returns int => self.id * 100;

    @graphql:ResourceConfig {inline: true}
    isolated resource function get day() returns Weekday => MONDAY;

    @graphql:ResourceConfig {inline: true}
    isolated resource function get tags() returns string[] => ["fiction", "classic"];

    @graphql:ResourceConfig {inline: true}
    isolated resource function get author() returns InlineAuthor => new (self.id, string `Author ${self.id}`);

    @graphql:ResourceConfig {inline: true}
    isolated resource function get price() returns decimal?|error => error("Price is not available");

    @graphql:ResourceConfig {inline: true}
    isolated resource function get excerpt(int length) returns string => self.title.substring(0, length);
}

isolated boolean inlineSiblingStarted = false;

public isolated service class InlineOrderProbe {
    isolated resource function get siblingStarted() returns boolean {
        foreach int i in 0 ..< 200 {
            lock {
                if inlineSiblingStarted {
                    return true;
                }
            }
            runtime:sleep(0.01);
        }
        return false;
    }
}

public isolated service class InlineOrderBook {
    @graphql:ResourceConfig {inline: true}
    isolated resource function get probe() returns InlineOrderProbe => new;

    isolated resource function get sibling() returns string {
        lock {
            inlineSiblingStarted = true;
        }
        return "started";
    }
}

public isolated service class InlinePrefetchBook {
    private string title = "";
    private string subtitle = "";

    isolated function preTitle(graphql:Context ctx) {
        lock {
            self.title = "Dune";
        }
    }

    isolated function loadSubtitle(graphql:Context ctx) {
        lock {
            self.subtitle = "A novel";
        }
    }

    @graphql:ResourceConfig {inline: true}
    isolated resource function get title() returns string {
        lock {
            return self.title;
        }
    }

    @graphql:ResourceConfig {inline: true, prefetchMethodName: "loadSubtitle"}
    isolated resource function get subtitle() returns string {
        lock {
            return self.subtitle;
        }
    }
}

public isolated service class InlineHierarchicalBook {
    @graphql:ResourceConfig {inline: true}
    isolated resource function get details/title() returns string => "Dune";
}

public service class NonIsolatedInlineBook {
    @graphql:ResourceConfig {inline: true}
    resource function get title() returns string => "Emma";
}

readonly service class InlineSuffixInterceptor {
    *graphql:Interceptor;

    isolated remote function execute(graphql:Context context, graphql:Field 'field) returns anydata|error {
        anydata result = context.resolve('field);
        return result is string ? result + "!" : result;
    }
}

isolated int inlineCacheHolderKind = 1;

public isolated service class InlineCacheLeaf {
    private final string label;

    isolated function init(string label) {
        self.label = label;
    }

    @graphql:ResourceConfig {
        cacheConfig: {
            maxAge: 180
        }
    }
    isolated resource function get c() returns string => self.label;
}

public isolated service class InlineCacheT1Child {
    @graphql:ResourceConfig {inline: true}
    isolated resource function get b() returns InlineCacheLeaf => new ("T1");
}

public isolated service class InlineCacheT2Child {
    isolated resource function get b(int x) returns InlineCacheLeaf => new ("T2");
}

public isolated distinct service class InlineCacheT1 {
    isolated resource function get a(int x) returns InlineCacheT1Child => new;
}

public isolated distinct service class InlineCacheT2 {
    @graphql:ResourceConfig {inline: true}
    isolated resource function get a() returns InlineCacheT2Child => new;
}

public type InlineCacheHolder InlineCacheT1|InlineCacheT2;

