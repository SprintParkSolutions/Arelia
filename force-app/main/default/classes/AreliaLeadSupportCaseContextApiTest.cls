@isTest
private class AreliaLeadSupportCaseContextApiTest {

    // ==========================================================
    // 1. GET ACTIVE LEAD STATUS
    // ==========================================================

    private static String getLeadStatus() {

        LeadStatus statusRecord = [
            SELECT MasterLabel
            FROM LeadStatus
            WHERE IsConverted = false
            ORDER BY SortOrder ASC
            LIMIT 1
        ];

        return statusRecord.MasterLabel;
    }

    // ==========================================================
    // 2. GET CONVERTED LEAD STATUS
    // ==========================================================

    private static String getConvertedStatus() {

        LeadStatus statusRecord = [
            SELECT MasterLabel
            FROM LeadStatus
            WHERE IsConverted = true
            ORDER BY SortOrder ASC
            LIMIT 1
        ];

        return statusRecord.MasterLabel;
    }

    // ==========================================================
    // 3. GET ACTIVE OPPORTUNITY STAGE
    // ==========================================================

    private static String getOpportunityStage() {

        for (Schema.PicklistEntry entry :
            Opportunity.StageName.getDescribe().getPicklistValues()) {

            if (entry.isActive()) {
                return entry.getValue();
            }
        }

        return 'Prospecting';
    }

    // ==========================================================
    // 4. CREATE TEST LEAD
    // ==========================================================

    private static Lead createLead(String suffix) {

        Lead leadRecord = new Lead(

            FirstName = 'Arelia',

            LastName = 'Context Test ' + suffix,

            Company = 'Arelia Context Test ' + suffix,

            Email = 'context.' + suffix + '@example.com',

            Phone = '9876543210',

            Status = getLeadStatus(),

            OwnerId = UserInfo.getUserId()
        );

        insert leadRecord;

        return leadRecord;
    }

private static Lead createConvertedLead() {

    Lead leadRecord = createLead('Converted');

    Id currentUserId = UserInfo.getUserId();

    // ======================================================
    // STEP 1: SUBMIT PROJECT REQUEST
    // ======================================================

    leadRecord.Project_Request_Submitted__c = true;

    update leadRecord;

    // ======================================================
    // STEP 2: MANAGER APPROVAL
    // ======================================================

    leadRecord.Site_Visit_Manager_Approval__c = true;

    update leadRecord;

    // ======================================================
    // STEP 3: SET APPROVAL STATUS
    // ======================================================

    leadRecord.Approval_Status__c = 'Approved';
    leadRecord.OwnerId = currentUserId;

    update leadRecord;

    // ======================================================
    // STEP 4: VERIFY ALL VALIDATION REQUIREMENTS
    // ======================================================

    leadRecord = [
        SELECT Id,
               OwnerId,
               Status,
               Project_Request_Submitted__c,
               Site_Visit_Manager_Approval__c,
               Approval_Status__c
        FROM Lead
        WHERE Id = :leadRecord.Id
        LIMIT 1
    ];

    System.assertEquals(
        true,
        leadRecord.Project_Request_Submitted__c,
        'Project Request must be submitted.'
    );

    System.assertEquals(
        true,
        leadRecord.Site_Visit_Manager_Approval__c,
        'Manager Approval must be completed.'
    );

    System.assertEquals(
        'Approved',
        leadRecord.Approval_Status__c,
        'Approval Status must be Approved.'
    );

    // ======================================================
    // STEP 5: CONVERT LEAD
    // ======================================================

    Database.LeadConvert conversion =
        new Database.LeadConvert();

    conversion.setLeadId(leadRecord.Id);

    conversion.setConvertedStatus(
        getConvertedStatus()
    );

    // Required for Queue-owned Leads.

    conversion.setOwnerId(currentUserId);

    conversion.setDoNotCreateOpportunity(true);

    Database.LeadConvertResult result =
        Database.convertLead(conversion, false);

    // ======================================================
    // STEP 6: CAPTURE CONVERSION ERRORS
    // ======================================================

    List<String> errors = new List<String>();

    if (!result.isSuccess()) {

        for (Database.Error errorRecord :
            result.getErrors()) {

            errors.add(
                String.valueOf(
                    errorRecord.getStatusCode()
                ) +
                ': ' +
                errorRecord.getMessage() +
                ' | Fields: ' +
                String.valueOf(errorRecord.getFields())
            );

            System.debug(
                LoggingLevel.ERROR,
                'LEAD CONVERSION ERROR: ' +
                errorRecord.getMessage()
            );
        }
    }

    System.assertEquals(
        true,
        result.isSuccess(),
        'Lead conversion failed: ' +
        String.join(errors, ' | ')
    );

    // ======================================================
    // STEP 7: RETRIEVE CONVERTED LEAD
    // ======================================================

    Lead convertedLead = [
        SELECT Id,
               IsConverted,
               OwnerId,
               ConvertedContactId,
               ConvertedAccountId,
               ConvertedOpportunityId
        FROM Lead
        WHERE Id = :leadRecord.Id
        LIMIT 1
    ];

    System.assertEquals(
        true,
        convertedLead.IsConverted,
        'Lead must be converted successfully.'
    );

    System.assertNotEquals(
        null,
        convertedLead.ConvertedContactId,
        'Converted Contact must be available.'
    );

    System.assertNotEquals(
        null,
        convertedLead.ConvertedAccountId,
        'Converted Account must be available.'
    );

    return convertedLead;
}

    // ==========================================================
    // 6. PREPARE REST REQUEST
    // ==========================================================

    private static void prepareRequest(String leadId) {

        RestRequest request = new RestRequest();

        request.requestURI =
            '/services/apexrest/arelia/lead-support-case-context';

        request.httpMethod = 'GET';

        if (leadId != null) {

            request.addParameter(
                'leadId',
                leadId
            );
        }

        RestContext.request = request;

        RestContext.response = new RestResponse();
    }

    // ==========================================================
    // 7. PARSE JSON RESPONSE
    // ==========================================================

    private static Map<String, Object> getResponseBody() {

        System.assertNotEquals(
            null,
            RestContext.response.responseBody,
            'Response body must be available.'
        );

        return (Map<String, Object>)
            JSON.deserializeUntyped(
                RestContext.response.responseBody.toString()
            );
    }

    // ==========================================================
    // 8. EXECUTE REST API
    // ==========================================================

    private static Map<String, Object> executeRequest(
        String leadId
    ) {

        prepareRequest(leadId);

        AreliaLeadSupportCaseContextApi.getContext();

        return getResponseBody();
    }

    // ==========================================================
    // 9. TEST MISSING LEAD ID
    // ==========================================================

    @isTest
    static void testMissingLeadId() {

        Test.startTest();

        Map<String, Object> response =
            executeRequest(null);

        Test.stopTest();

        System.assertEquals(
            400,
            RestContext.response.statusCode
        );

        System.assertEquals(
            false,
            response.get('success')
        );

        System.assertEquals(
            'leadId is required',
            response.get('message')
        );
    }

    // ==========================================================
    // 10. TEST EMPTY LEAD ID
    // ==========================================================

    @isTest
    static void testEmptyLeadId() {

        Test.startTest();

        Map<String, Object> response =
            executeRequest('');

        Test.stopTest();

        System.assertEquals(
            400,
            RestContext.response.statusCode
        );

        System.assertEquals(
            false,
            response.get('success')
        );

        System.assertEquals(
            'leadId is required',
            response.get('message')
        );
    }

    // ==========================================================
    // 11. TEST WHITESPACE LEAD ID
    // ==========================================================

    @isTest
    static void testWhitespaceLeadId() {

        Test.startTest();

        Map<String, Object> response =
            executeRequest('   ');

        Test.stopTest();

        System.assertEquals(
            400,
            RestContext.response.statusCode
        );

        System.assertEquals(
            false,
            response.get('success')
        );

        System.assertEquals(
            'leadId is required',
            response.get('message')
        );
    }

    // ==========================================================
    // 12. TEST LEAD NOT FOUND
    // ==========================================================

    @isTest
    static void testLeadNotFound() {

        Test.startTest();

        Map<String, Object> response =
            executeRequest('00Q000000000001');

        Test.stopTest();

        System.assertEquals(
            404,
            RestContext.response.statusCode
        );

        System.assertEquals(
            false,
            response.get('success')
        );

        System.assertEquals(
            'Lead was not found for this session',
            response.get('message')
        );
    }

    // ==========================================================
    // 13. TEST UNCONVERTED LEAD
    // ==========================================================

    @isTest
    static void testUnconvertedLead() {

        Lead leadRecord =
            createLead('Unconverted');

        Test.startTest();

        Map<String, Object> response =
            executeRequest(
                String.valueOf(leadRecord.Id)
            );

        Test.stopTest();

        System.assertEquals(
            200,
            RestContext.response.statusCode
        );

        System.assertEquals(
            true,
            response.get('success')
        );

        System.assertEquals(
            'No converted Contact is available',
            response.get('message')
        );

        List<Object> projects =
            (List<Object>) response.get('projects');

        List<Object> opportunities =
            (List<Object>) response.get('opportunities');

        System.assertEquals(
            0,
            projects.size(),
            'Unconverted Lead must not return Projects.'
        );

        System.assertEquals(
            0,
            opportunities.size(),
            'Unconverted Lead must not return Opportunities.'
        );

        System.assertNotEquals(
            null,
            response.get('issueTypes')
        );

        System.assertNotEquals(
            null,
            response.get('priorities')
        );
    }

    // ==========================================================
    // 14. TEST ISSUE TYPE AND PRIORITY PICKLISTS
    // ==========================================================

    @isTest
    static void testPicklistValues() {

        Lead leadRecord =
            createLead('Picklists');

        Test.startTest();

        Map<String, Object> response =
            executeRequest(
                String.valueOf(leadRecord.Id)
            );

        Test.stopTest();

        System.assertEquals(
            200,
            RestContext.response.statusCode
        );

        System.assertEquals(
            true,
            response.get('success')
        );

        // ------------------------------------------------------
        // EXPECTED PICKLIST VALUES
        // ------------------------------------------------------

        Set<String> expectedIssueTypes =
            new Set<String>();

        Set<String> expectedPriorities =
            new Set<String>();

        for (Schema.PicklistEntry entry :
            Case.Issue_Type__c.getDescribe().getPicklistValues()) {

            if (entry.isActive()) {

                expectedIssueTypes.add(
                    entry.getValue()
                );
            }
        }

        for (Schema.PicklistEntry entry :
            Case.Priority.getDescribe().getPicklistValues()) {

            if (entry.isActive()) {

                expectedPriorities.add(
                    entry.getValue()
                );
            }
        }

        // ------------------------------------------------------
        // ACTUAL API PICKLIST VALUES
        // ------------------------------------------------------

        Set<String> actualIssueTypes =
            new Set<String>();

        Set<String> actualPriorities =
            new Set<String>();

        for (Object value :
            (List<Object>) response.get('issueTypes')) {

            actualIssueTypes.add(
                String.valueOf(value)
            );
        }

        for (Object value :
            (List<Object>) response.get('priorities')) {

            actualPriorities.add(
                String.valueOf(value)
            );
        }

        System.assertEquals(
            expectedIssueTypes,
            actualIssueTypes,
            'Issue Types must match Salesforce active values.'
        );

        System.assertEquals(
            expectedPriorities,
            actualPriorities,
            'Priorities must match Salesforce active values.'
        );
    }

    // ==========================================================
    // 15. TEST CONVERTED LEAD WITH OPPORTUNITY AND PROJECT
    // ==========================================================

    @isTest
    static void testConvertedLeadContext() {

        // ------------------------------------------------------
        // CREATE CONVERTED LEAD
        // ------------------------------------------------------

        Lead convertedLead =
            createConvertedLead();

        Id contactId =
            convertedLead.ConvertedContactId;

        Id accountId =
            convertedLead.ConvertedAccountId;

        System.assertNotEquals(
            null,
            contactId
        );

        System.assertNotEquals(
            null,
            accountId
        );

        // ------------------------------------------------------
        // CREATE OPPORTUNITY WITHOUT PROJECT
        // ------------------------------------------------------

        Opportunity standaloneOpportunity =
            new Opportunity(

                Name = 'Context Standalone Opportunity',

                AccountId = accountId,

                StageName = getOpportunityStage(),

                CloseDate = Date.today().addDays(30),

                Primary_Contact__c = contactId,

                OwnerId = UserInfo.getUserId()
            );

        insert standaloneOpportunity;

        // ------------------------------------------------------
        // CREATE OPPORTUNITY WITH PROJECT
        // ------------------------------------------------------

        Opportunity linkedOpportunity =
            new Opportunity(

                Name = 'Context Linked Opportunity',

                AccountId = accountId,

                StageName = getOpportunityStage(),

                CloseDate = Date.today().addDays(30),

                Primary_Contact__c = contactId,

                OwnerId = UserInfo.getUserId()
            );

        insert linkedOpportunity;

        // ------------------------------------------------------
        // CREATE LINKED PROJECT
        // ------------------------------------------------------

        Project__c projectRecord =
            new Project__c(

                Name = 'Context Linked Project',

                Client__c = contactId,

                Project_Name__c =
                    linkedOpportunity.Id,

                Project_Status__c = 'Active',

                Status__c = 'In Progress',

                Supervisor_Estimated_Budget__c =
                    100000
            );

        insert projectRecord;

        // ------------------------------------------------------
        // EXECUTE REST API
        // ------------------------------------------------------

        Test.startTest();

        Map<String, Object> response =
            executeRequest(
                String.valueOf(convertedLead.Id)
            );

        Test.stopTest();

        // ------------------------------------------------------
        // VALIDATE SUCCESS RESPONSE
        // ------------------------------------------------------

        System.assertEquals(
            200,
            RestContext.response.statusCode,
            'API response: ' +
            JSON.serialize(response)
        );

        System.assertEquals(
            true,
            response.get('success')
        );

        System.assertEquals(
            'Context loaded successfully',
            response.get('message')
        );

        List<Object> projectData =
            (List<Object>) response.get('projects');

        List<Object> opportunityData =
            (List<Object>) response.get('opportunities');

        System.assertNotEquals(
            null,
            projectData
        );

        System.assertNotEquals(
            null,
            opportunityData
        );

        Boolean projectFound = false;

        Boolean standaloneOpportunityFound = false;

        Boolean linkedOpportunityFound = false;

        // ------------------------------------------------------
        // VALIDATE PROJECT RESPONSE
        // ------------------------------------------------------

        for (Object item : projectData) {

            Map<String, Object> row =
                (Map<String, Object>) item;

            if (
                String.valueOf(row.get('id')) ==
                String.valueOf(projectRecord.Id)
            ) {

                projectFound = true;

                System.assertEquals(
                    'project',
                    row.get('kind')
                );

                System.assertEquals(
                    String.valueOf(linkedOpportunity.Id),
                    String.valueOf(
                        row.get('opportunityId')
                    )
                );

                System.assertEquals(
                    'Active',
                    row.get('status')
                );

                System.assertNotEquals(
                    null,
                    row.get('name')
                );
            }
        }

        // ------------------------------------------------------
        // VALIDATE OPPORTUNITY RESPONSE
        // ------------------------------------------------------

        for (Object item : opportunityData) {

            Map<String, Object> row =
                (Map<String, Object>) item;

            String recordId =
                String.valueOf(row.get('id'));

            if (
                recordId ==
                String.valueOf(standaloneOpportunity.Id)
            ) {

                standaloneOpportunityFound = true;

                System.assertEquals(
                    'opportunity',
                    row.get('kind')
                );

                System.assertEquals(
                    'Context Standalone Opportunity',
                    row.get('name')
                );

                System.assertNotEquals(
                    null,
                    row.get('status')
                );
            }

            if (
                recordId ==
                String.valueOf(linkedOpportunity.Id)
            ) {

                linkedOpportunityFound = true;
            }
        }

        // ------------------------------------------------------
        // FINAL BUSINESS LOGIC ASSERTIONS
        // ------------------------------------------------------

        System.assertEquals(
            true,
            projectFound,
            'Linked Project must be returned.'
        );

        System.assertEquals(
            true,
            standaloneOpportunityFound,
            'Opportunity without Project must be returned.'
        );

        System.assertEquals(
            false,
            linkedOpportunityFound,
            'Opportunity with Project must be excluded.'
        );

        System.assertNotEquals(
            null,
            response.get('issueTypes')
        );

        System.assertNotEquals(
            null,
            response.get('priorities')
        );
    }

    // ==========================================================
    // 16. TEST INVALID LEAD ID FORMAT
    // ==========================================================

    @isTest
    static void testInvalidLeadId() {

        Test.startTest();

        Map<String, Object> response =
            executeRequest('INVALID_LEAD_ID');

        Test.stopTest();

        System.assert(

            RestContext.response.statusCode == 500 ||

            RestContext.response.statusCode == 404,

            'Invalid Lead ID must not succeed.'
        );

        System.assertEquals(
            false,
            response.get('success')
        );

        System.assertNotEquals(
            null,
            response.get('message')
        );
    }

    // ==========================================================
    // 17. TEST EXCEPTION HANDLING
    // ==========================================================

    @isTest
    static void testExceptionHandling() {

        RestContext.request = null;

        RestContext.response =
            new RestResponse();

        Test.startTest();

        AreliaLeadSupportCaseContextApi.getContext();

        Test.stopTest();

        System.assertEquals(
            500,
            RestContext.response.statusCode
        );

        Map<String, Object> response =
            getResponseBody();

        System.assertEquals(
            false,
            response.get('success')
        );

        System.assertNotEquals(
            null,
            response.get('message')
        );
    }

    // ==========================================================
    // 18. TEST RESPONSE CONTENT TYPE
    // ==========================================================

    @isTest
    static void testResponseContentType() {

        Test.startTest();

        Map<String, Object> response =
            executeRequest(null);

        Test.stopTest();

        System.assertEquals(
            'application/json',
            RestContext.response.headers.get(
                'Content-Type'
            )
        );

        System.assertEquals(
            false,
            response.get('success')
        );
    }
}