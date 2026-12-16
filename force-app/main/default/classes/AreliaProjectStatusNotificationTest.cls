@IsTest
private class AreliaProjectStatusNotificationTest {

    // =====================================================
    // 1. TEST DATA HELPERS
    // =====================================================

    private static Id getProjectId(Integer sequenceNumber) {

        String prefix = Project__c.SObjectType
            .getDescribe().getKeyPrefix();

        String suffix =
            '000000000000' + String.valueOf(sequenceNumber);

        return (Id)(
            prefix + suffix.substring(suffix.length() - 12)
        );
    }

    private static Id getContactId() {
        return (Id)'003000000000001';
    }

    private static Project__c createProject(
        Id projectId,
        Id contactId,
        String status,
        Map<String, Object> extraFields
    ) {

        Map<String, Object> fields = new Map<String, Object>{
            'Id' => projectId,
            'Name' => 'Arelia Test Project',
            'Client__c' => contactId,
            'Status__c' => status,
            'Project_Status__c' => 'Active',
            'Supervisor_Estimated_Budget__c' => 100000
        };

        if (extraFields != null) {
            fields.putAll(extraFields);
        }

        return (Project__c) JSON.deserialize(
            JSON.serialize(fields),
            Project__c.class
        );
    }

    // =====================================================
    // 2. AFTER INSERT HELPER
    // =====================================================

    private static void executeInsert(
        List<Project__c> projects,
        Integer expectedJobs
    ) {

        Integer jobsBefore = Limits.getQueueableJobs();

        AreliaProjectStatusNotificationHandler.handleAfterInsert(
            projects
        );

        System.assertEquals(
            expectedJobs,
            Limits.getQueueableJobs() - jobsBefore,
            'Unexpected number of insert notification jobs.'
        );
    }

    // =====================================================
    // 3. AFTER UPDATE HELPER
    // =====================================================

    private static void executeUpdate(
        Project__c oldProject,
        Project__c newProject,
        Integer expectedJobs
    ) {

        Integer jobsBefore = Limits.getQueueableJobs();

        Map<Id, Project__c> oldProjectMap =
            new Map<Id, Project__c>{
                oldProject.Id => oldProject
            };

        List<Project__c> newProjectList =
            new List<Project__c>{newProject};

        AreliaProjectStatusNotificationHandler.handleAfterUpdate(
            newProjectList,
            oldProjectMap
        );

        System.assertEquals(
            expectedJobs,
            Limits.getQueueableJobs() - jobsBefore,
            'Unexpected number of update notification jobs.'
        );
    }

    // =====================================================
    // 4. COMMON FIELD CHANGE HELPER
    // =====================================================

    private static void verifyFieldChange(
        String fieldName,
        Object oldValue,
        Object newValue,
        Integer expectedJobs
    ) {

        Id projectId = getProjectId(1);

        Project__c oldProject = createProject(
            projectId,
            getContactId(),
            'In Progress',
            new Map<String, Object>{
                fieldName => oldValue
            }
        );

        Project__c newProject = createProject(
            projectId,
            getContactId(),
            'In Progress',
            new Map<String, Object>{
                fieldName => newValue
            }
        );

        executeUpdate(
            oldProject,
            newProject,
            expectedJobs
        );
    }

    // =====================================================
    // 5. WEEKLY LINK HELPER
    // =====================================================

    private static void verifyWeeklyLinkChange(
        String oldLink,
        String newLink,
        Integer expectedJobs
    ) {

        verifyFieldChange(
            'Weekly_Update_External_Link__c',
            oldLink,
            newLink,
            expectedJobs
        );
    }

    // =====================================================
    // 6. EXISTING PROJECT COMPLETION TEST
    // =====================================================

    @IsTest
    static void testHandleAfterUpdateEnqueuesPushNotification() {

        Test.startTest();

        verifyFieldChange(
            'Project_Completion_Status__c',
            0,
            100,
            1
        );

        Test.stopTest();
    }

    // =====================================================
    // 7. NULL AND EMPTY INPUTS
    // =====================================================

    @IsTest
    static void testNullAndEmptyInputs() {

        Test.startTest();

        AreliaProjectStatusNotificationHandler.handleAfterInsert(
            null
        );

        AreliaProjectStatusNotificationHandler.handleAfterInsert(
            new List<Project__c>()
        );

        AreliaProjectStatusNotificationHandler.handleAfterUpdate(
            null,
            null
        );

        AreliaProjectStatusNotificationHandler.handleAfterUpdate(
            new List<Project__c>(),
            new Map<Id, Project__c>()
        );

        AreliaProjectStatusNotificationHandler.handleAfterUpdate(
            new List<Project__c>{
                new Project__c()
            },
            null
        );

        System.assertEquals(
            0,
            Limits.getQueueableJobs(),
            'Invalid inputs must not queue notifications.'
        );

        Test.stopTest();
    }

    // =====================================================
    // 8. PROJECT INITIATED AFTER INSERT
    // =====================================================

    @IsTest
    static void testProjectInitiatedAfterInsert() {

        Project__c project = createProject(
            getProjectId(1),
            getContactId(),
            'Initiated',
            null
        );

        Test.startTest();

        executeInsert(
            new List<Project__c>{project},
            1
        );

        Test.stopTest();
    }

    // =====================================================
    // 9. CASE-INSENSITIVE INITIATED STATUS
    // =====================================================

    @IsTest
    static void testInitiatedStatusCaseInsensitive() {

        Project__c project = createProject(
            getProjectId(1),
            getContactId(),
            '  INITIATED  ',
            null
        );

        Test.startTest();

        executeInsert(
            new List<Project__c>{project},
            1
        );

        Test.stopTest();
    }

    // =====================================================
    // 10. NON-INITIATED AND BLANK STATUS
    // =====================================================

    @IsTest
    static void testNonInitiatedProjects() {

        Project__c project1 = createProject(
            getProjectId(1),
            getContactId(),
            'In Progress',
            null
        );

        Project__c project2 = createProject(
            getProjectId(2),
            getContactId(),
            null,
            null
        );

        Test.startTest();

        executeInsert(
            new List<Project__c>{
                project1,
                project2
            },
            0
        );

        Test.stopTest();
    }

    // =====================================================
    // 11. STATUS CHANGED TO INITIATED
    // =====================================================

    @IsTest
    static void testStatusChangedToInitiated() {

        Id projectId = getProjectId(1);

        Project__c oldProject = createProject(
            projectId,
            getContactId(),
            'In Progress',
            null
        );

        Project__c newProject = createProject(
            projectId,
            getContactId(),
            'Initiated',
            new Map<String, Object>{
                'Description__c' => 'Project initiated'
            }
        );

        Test.startTest();

        executeUpdate(
            oldProject,
            newProject,
            1
        );

        Test.stopTest();
    }

    // =====================================================
    // 12. CLIENT ASSIGNED AFTER PROJECT CREATION
    // =====================================================

    @IsTest
    static void testClientAssignedLater() {

        Id projectId = getProjectId(1);

        Project__c oldProject = createProject(
            projectId,
            null,
            'Initiated',
            null
        );

        Project__c newProject = createProject(
            projectId,
            getContactId(),
            'Initiated',
            null
        );

        Test.startTest();

        executeUpdate(
            oldProject,
            newProject,
            1
        );

        Test.stopTest();
    }

    // =====================================================
    // 13. PROJECT WITHOUT CLIENT
    // =====================================================

    @IsTest
    static void testProjectWithoutClient() {

        Project__c project = createProject(
            getProjectId(1),
            null,
            'Initiated',
            new Map<String, Object>{
                'Weekly_Update_External_Link__c' =>
                    'https://example.com/report'
            }
        );

        Project__c oldProject = createProject(
            getProjectId(2),
            null,
            'In Progress',
            null
        );

        Project__c newProject = createProject(
            getProjectId(2),
            null,
            'Completed',
            null
        );

        Test.startTest();

        executeInsert(
            new List<Project__c>{project},
            0
        );

        executeUpdate(
            oldProject,
            newProject,
            0
        );

        Test.stopTest();
    }

    // =====================================================
    // 14. PROJECT WITHOUT ID
    // =====================================================

    @IsTest
    static void testProjectWithoutId() {

        Project__c project = createProject(
            null,
            getContactId(),
            'Initiated',
            new Map<String, Object>{
                'Weekly_Update_External_Link__c' =>
                    'https://example.com/report'
            }
        );

        Test.startTest();

        executeInsert(
            new List<Project__c>{project},
            0
        );

        Test.stopTest();
    }

    // =====================================================
    // 15. PROJECT STATUS UPDATE
    // =====================================================

    @IsTest
    static void testProjectStatusUpdate() {

        Test.startTest();

        verifyFieldChange(
            'Status__c',
            'In Progress',
            'Completed',
            1
        );

        Test.stopTest();
    }

    // =====================================================
    // 16. PROJECT BUDGET UPDATE
    // =====================================================

    @IsTest
    static void testBudgetUpdate() {

        Test.startTest();

        verifyFieldChange(
            'Supervisor_Estimated_Budget__c',
            100000,
            200000,
            1
        );

        Test.stopTest();
    }

    // =====================================================
    // 17. PROJECT SCHEDULE UPDATE
    // =====================================================

    @IsTest
    static void testProjectScheduleUpdate() {

        Schema.SObjectField startDateField =
            Project__c.SObjectType.getDescribe()
                .fields.getMap().get('Start_Date__c');

        System.assertNotEquals(
            null,
            startDateField,
            'Start_Date__c must exist.'
        );

        Object oldDate;
        Object newDate;

        if (
            startDateField.getDescribe().getType() ==
            Schema.DisplayType.DateTime
        ) {

            oldDate = System.now();
            newDate = System.now().addDays(10);

        } else {

            oldDate = Date.today();
            newDate = Date.today().addDays(10);
        }

        Test.startTest();

        verifyFieldChange(
            'Start_Date__c',
            oldDate,
            newDate,
            1
        );

        Test.stopTest();
    }

    // =====================================================
    // 18. PROJECT DESCRIPTION UPDATE
    // =====================================================

    @IsTest
    static void testDescriptionUpdate() {

        Test.startTest();

        verifyFieldChange(
            'Description__c',
            'Original project description',
            'Updated project description',
            1
        );

        Test.stopTest();
    }

    // =====================================================
    // 19. NO WATCHED FIELD CHANGES
    // =====================================================

    @IsTest
    static void testNoFieldChanges() {

        Test.startTest();

        verifyFieldChange(
            'Description__c',
            'Same description',
            'Same description',
            0
        );

        Test.stopTest();
    }

    // =====================================================
    // 20. MULTIPLE WATCHED FIELDS CHANGED
    // =====================================================

    @IsTest
    static void testMultipleFieldChanges() {

        Id projectId = getProjectId(1);

        Project__c oldProject = createProject(
            projectId,
            getContactId(),
            'In Progress',
            null
        );

        Project__c newProject = createProject(
            projectId,
            getContactId(),
            'Completed',
            new Map<String, Object>{
                'Supervisor_Estimated_Budget__c' => 250000,
                'Description__c' => 'Updated project'
            }
        );

        Test.startTest();

        executeUpdate(
            oldProject,
            newProject,
            1
        );

        Test.stopTest();
    }

    // =====================================================
    // 21. OLD PROJECT NOT AVAILABLE
    // =====================================================

    @IsTest
    static void testOldProjectNotFound() {

        Project__c project = createProject(
            getProjectId(1),
            getContactId(),
            'In Progress',
            null
        );

        Test.startTest();

        AreliaProjectStatusNotificationHandler.handleAfterUpdate(
            new List<Project__c>{project},
            new Map<Id, Project__c>()
        );

        System.assertEquals(
            0,
            Limits.getQueueableJobs()
        );

        Test.stopTest();
    }

    // =====================================================
    // 22. WEEKLY UPDATE LINK AFTER INSERT
    // =====================================================

    @IsTest
    static void testWeeklyUpdateAfterInsert() {

        Project__c project = createProject(
            getProjectId(1),
            getContactId(),
            'In Progress',
            new Map<String, Object>{
                'Weekly_Update_External_Link__c' =>
                    'https://example.com/week1'
            }
        );

        Test.startTest();

        executeInsert(
            new List<Project__c>{project},
            1
        );

        Test.stopTest();
    }

    // =====================================================
    // 23. INITIATED AND WEEKLY UPDATE AFTER INSERT
    // =====================================================

    @IsTest
    static void testInitiatedAndWeeklyUpdate() {

        Project__c project = createProject(
            getProjectId(1),
            getContactId(),
            'Initiated',
            new Map<String, Object>{
                'Weekly_Update_External_Link__c' =>
                    'https://example.com/week1'
            }
        );

        Test.startTest();

        executeInsert(
            new List<Project__c>{project},
            2
        );

        Test.stopTest();
    }

    // =====================================================
    // 24. NEW WEEKLY UPDATE LINK
    // =====================================================

    @IsTest
    static void testWeeklyUpdateLinkAdded() {

        Test.startTest();

        verifyWeeklyLinkChange(
            null,
            'https://example.com/week1',
            1
        );

        verifyWeeklyLinkChange(
            'https://example.com/week1',
            'https://example.com/week1; ' +
            'https://example.com/week2',
            1
        );

        Test.stopTest();
    }

    // =====================================================
    // 25. WEEKLY UPDATE LINK REPLACED
    // =====================================================

    @IsTest
    static void testWeeklyUpdateLinkReplaced() {

        Test.startTest();

        verifyWeeklyLinkChange(
            'https://example.com/week1',
            'https://example.com/week2',
            1
        );

        Test.stopTest();
    }

    // =====================================================
    // 26. DUPLICATE WEEKLY UPDATE LINK
    // =====================================================

    @IsTest
    static void testDuplicateWeeklyLink() {

        Test.startTest();

        verifyWeeklyLinkChange(
            'https://example.com/week1',
            'https://example.com/week1; ' +
            'https://example.com/week1',
            0
        );

        verifyWeeklyLinkChange(
            'https://example.com/week1',
            'https://example.com/week1',
            0
        );

        Test.stopTest();
    }

    // =====================================================
    // 27. WEEKLY UPDATE LINK REMOVED
    // =====================================================

    @IsTest
    static void testWeeklyLinkRemoved() {

        Test.startTest();

        verifyWeeklyLinkChange(
            'https://example.com/week1',
            null,
            0
        );

        verifyWeeklyLinkChange(
            'https://example.com/week1; ' +
            'https://example.com/week2',
            'https://example.com/week1',
            0
        );

        Test.stopTest();
    }

    // =====================================================
    // 28. WEEKLY LINKS REORDERED
    // =====================================================

    @IsTest
    static void testWeeklyLinksReordered() {

        Test.startTest();

        verifyWeeklyLinkChange(
            'https://example.com/week1; ' +
            'https://example.com/week2',
            'https://example.com/week2; ' +
            'https://example.com/week1',
            0
        );

        Test.stopTest();
    }

    // =====================================================
    // 29. INVALID WEEKLY UPDATE LINKS
    // =====================================================

    @IsTest
    static void testInvalidWeeklyLinks() {

        Test.startTest();

        verifyWeeklyLinkChange(
            null,
            'Invalid URL',
            0
        );

        verifyWeeklyLinkChange(
            null,
            'ftp://example.com/report',
            0
        );

        verifyWeeklyLinkChange(
            null,
            '   ',
            0
        );

        Test.stopTest();
    }

    // =====================================================
    // 30. MULTIPLE WEEKLY URL FORMATS
    // =====================================================

    @IsTest
    static void testMultipleWeeklyUrlFormats() {

        Test.startTest();

        verifyWeeklyLinkChange(
            null,
            'https://example.com/week1, ' +
            'http://example.com/week2; ' +
            'https://example.com/week3\n' +
            'https://example.com/week4',
            1
        );

        Test.stopTest();
    }

    // =====================================================
    // 31. WEEKLY URL QUERY PARAMETERS
    // =====================================================

    @IsTest
    static void testWeeklyLinkQueryParameters() {

        String firstUrl =
            'https://example.com/report?values=a,b;c';

        String secondUrl =
            'https://example.com/report2';

        Test.startTest();

        verifyWeeklyLinkChange(
            firstUrl,
            firstUrl + '; ' + firstUrl,
            0
        );

        verifyWeeklyLinkChange(
            firstUrl,
            firstUrl + '; ' + secondUrl,
            1
        );

        Test.stopTest();
    }

    // =====================================================
    // 32. WEEKLY UPDATE WITHOUT OLD PROJECT
    // =====================================================

    @IsTest
    static void testWeeklyUpdateWithoutOldProject() {

        Project__c project = createProject(
            getProjectId(1),
            getContactId(),
            'In Progress',
            new Map<String, Object>{
                'Weekly_Update_External_Link__c' =>
                    'https://example.com/week1'
            }
        );

        Test.startTest();

        AreliaProjectStatusNotificationHandler.handleAfterUpdate(
            new List<Project__c>{project},
            new Map<Id, Project__c>()
        );

        System.assertEquals(
            1,
            Limits.getQueueableJobs(),
            'New weekly update should queue notification.'
        );

        Test.stopTest();
    }

    // =====================================================
    // 33. STATUS AND WEEKLY UPDATE TOGETHER
    // =====================================================

    @IsTest
    static void testStatusAndWeeklyUpdate() {

        Id projectId = getProjectId(1);

        Project__c oldProject = createProject(
            projectId,
            getContactId(),
            'In Progress',
            null
        );

        Project__c newProject = createProject(
            projectId,
            getContactId(),
            'Completed',
            new Map<String, Object>{
                'Weekly_Update_External_Link__c' =>
                    'https://example.com/week2'
            }
        );

        Test.startTest();

        executeUpdate(
            oldProject,
            newProject,
            2
        );

        Test.stopTest();
    }

    // =====================================================
    // 34. INITIATED TRANSITION WITH WEEKLY UPDATE
    // =====================================================

    @IsTest
    static void testInitiatedTransitionWithWeeklyUpdate() {

        Id projectId = getProjectId(1);

        Project__c oldProject = createProject(
            projectId,
            getContactId(),
            'In Progress',
            null
        );

        Project__c newProject = createProject(
            projectId,
            getContactId(),
            'Initiated',
            new Map<String, Object>{
                'Weekly_Update_External_Link__c' =>
                    'https://example.com/week2'
            }
        );

        Test.startTest();

        executeUpdate(
            oldProject,
            newProject,
            2
        );

        Test.stopTest();
    }

    // =====================================================
    // 35. MULTIPLE PROJECT NOTIFICATIONS
    // =====================================================

    @IsTest
    static void testMultipleProjects() {

        Project__c project1 = createProject(
            getProjectId(1),
            getContactId(),
            'Initiated',
            null
        );

        Project__c project2 = createProject(
            getProjectId(2),
            getContactId(),
            'Initiated',
            null
        );

        Project__c project3 = createProject(
            getProjectId(3),
            getContactId(),
            'In Progress',
            new Map<String, Object>{
                'Weekly_Update_External_Link__c' =>
                    'https://example.com/week3'
            }
        );

        Test.startTest();

        executeInsert(
            new List<Project__c>{
                project1,
                project2,
                project3
            },
            3
        );

        Test.stopTest();
    }

    // =====================================================
    // 36. QUEUEABLE GOVERNOR LIMIT
    // =====================================================

    @IsTest
    static void testQueueableLimit() {

        Project__c project = createProject(
            getProjectId(1),
            getContactId(),
            'In Progress',
            new Map<String, Object>{
                'Weekly_Update_External_Link__c' =>
                    'https://example.com/week1'
            }
        );

        Test.startTest();

        Integer queueLimit =
            Limits.getLimitQueueableJobs();

        for (Integer i = 0; i < queueLimit; i++) {

            AreliaPushNotificationService.sendToContactAsync(
                null,
                'Queueable Limit Test',
                'Testing governor limit',
                'GENERAL',
                null
            );
        }

        System.assertEquals(
            queueLimit,
            Limits.getQueueableJobs(),
            'Queueable limit should be reached.'
        );

        executeInsert(
            new List<Project__c>{project},
            0
        );

        System.assertEquals(
            queueLimit,
            Limits.getQueueableJobs(),
            'Weekly notification must respect queueable limit.'
        );

        Test.stopTest();
    }
}