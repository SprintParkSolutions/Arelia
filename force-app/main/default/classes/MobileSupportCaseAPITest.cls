/**
 * @description Test class for MobileSupportCaseAPI.
 * Covers Opportunity-stage and Project-stage case creation, request validation, ownership validation, exception handling and support case history retrieval.
 */
@IsTest
private class MobileSupportCaseAPITest {

    private static final String API_URI = '/services/apexrest/mobileSupportCase';
    private static final String CASE_SUBJECT = 'App Crashing';
    private static final String CASE_DESCRIPTION = 'The app crashes on the login screen.';
    private static final String SUCCESS_MESSAGE = 'Case created successfully';
    private static final String CLIENT_EMAIL = 'client@supporttest.example';
    private static final String OTHER_CLIENT_EMAIL = 'other@supporttest.example';

    // =====================================================
    // TEST DATA SETUP
    // =====================================================

    /**
     * @description Creates isolated test contacts.
     */
    @TestSetup
    static void setupTestData() {

        TestDataUtility.createContact('Support Client', CLIENT_EMAIL, 'password123');
        TestDataUtility.createContact('Other Client', OTHER_CLIENT_EMAIL, 'password123');
    }

    /**
     * @description Retrieves a test contact by email.
     * @param email Contact email address.
     * @return Contact Test contact record.
     */
    private static Contact getContact(String email) {

        return [SELECT Id, Name, Email, AccountId FROM Contact WHERE Email = :email LIMIT 1];
    }

    /**
     * @description Creates an Opportunity linked to a Contact.
     * @param client Contact associated with the Opportunity.
     * @return Opportunity Created Opportunity.
     */
    private static Opportunity createOpportunity(Contact client) {

        Opportunity opportunity = new Opportunity(
            Name = 'Support Test Opportunity',
            StageName = 'Proposal',
            CloseDate = Date.today().addDays(30),
            AccountId = client.AccountId,
            Primary_Contact__c = client.Id,
            Email__c = client.Email,
            RecordTypeId = AreliaUtility.getAreliaOpportunityRecordTypeId()
        );
        insert opportunity;
        return opportunity;
    }

    /**
     * @description Creates a Project associated with a Contact
     * and an Opportunity.
     * @param client Contact associated with the Project.
     * @param opportunityId Related Opportunity Id.
     * @return Project__c Created Project.
     */
    private static Project__c createProject(Contact client, Id opportunityId) {

        Project__c project = new Project__c(
            Name = 'Support Test Project',
            Client__c = client.Id,
            Project_Name__c = opportunityId,
            Status__c = 'In Progress',
            Project_Status__c = 'Active',
            Supervisor_Estimated_Budget__c = 100000,
            RecordTypeId = AreliaUtility.getAreliaProjectRecordTypeId()
        );

        insert project;
        return project;
    }

    /**
     * @description Builds a standard case creation payload.
     * @param contactId Contact Id.
     * @return Map<String, Object> Request payload.
     */
    private static Map<String, Object> buildPayload(Id contactId) {

        return new Map<String, Object>{
            'contactId' => contactId,
            'subject' => CASE_SUBJECT,
            'description' => CASE_DESCRIPTION,
            'priority' => 'High',
            'category' => 'Technical'
        };
    }

    /**
     * @description Configures the REST context for POST requests.
     * @param body JSON request body.
     */
    private static void setupPostRequest(String body) {

        RestRequest request = new RestRequest();
        request.requestURI = API_URI;
        request.httpMethod = 'POST';
        request.addHeader('Content-Type', 'application/json');
        if (body != null) {
            request.requestBody = Blob.valueOf(body);
        }
        RestContext.request = request;
        RestContext.response = new RestResponse();
    }

    /**
     * @description Configures the REST context for GET requests.
     * @param contactId Contact Id request parameter.
     */
    private static void setupGetRequest(String contactId) {

        RestRequest request = new RestRequest();
        request.requestURI = API_URI;
        request.httpMethod = 'GET';
        if (contactId != null) {
            request.addParameter('contactId', contactId);
        }
        RestContext.request = request;
        RestContext.response = new RestResponse();
    }

    /**
     * @description Executes a case creation request.
     * @param payload Request payload.
     * @return MobileSupportCaseAPI.CaseResponse API response.
     */
    private static MobileSupportCaseAPI.CaseResponse
        executeCaseRequest(Map<String, Object> payload) {

        setupPostRequest(JSON.serialize(payload));
        Test.startTest();
        MobileSupportCaseAPI.CaseResponse response = MobileSupportCaseAPI.createCase();
        Test.stopTest();
        return response;
    }

    /**
     * @description Retrieves the created Case for verification.
     * @param caseId Created Case Id.
     * @return Case Created Case record.
     */
    private static Case getCreatedCase(String caseId) {

        return [
            SELECT Id, CaseNumber, Subject, Description, Origin,
                   ContactId, Priority, Status, Type, Other_Category__c, Project__c, Opportunity__c, RecordTypeId
            FROM Case WHERE Id = :caseId LIMIT 1
        ];
    }

    /**
     * @description Verifies a failed case creation response.
     * @param response API response.
     * @param expectedMessage Expected validation message.
     */
    private static void assertFailure(MobileSupportCaseAPI.CaseResponse response, String expectedMessage) {

        System.assertEquals(false, response.success, 'Case creation should fail.');
        System.assertEquals(expectedMessage, response.message, 'Validation message mismatch.');
        System.assertEquals(null, response.caseId, 'A Case Id should not be returned.');
        System.assertEquals(null, response.caseNumber, 'A Case Number should not be returned.');
    }

    /**
     * @description Verifies failure with a platform-generated error message.
     * @param response API response.
     * @param expectedFragment Stable portion of the exception message.
     */
    private static void assertFailureContains(
        MobileSupportCaseAPI.CaseResponse response, String expectedFragment
    ) {
        System.assertEquals(false, response.success, 'Case creation should fail.');
        System.assertNotEquals(null, response.message, 'Error message must be returned.');
        System.assert(response.message.contains(expectedFragment),
            'Unexpected error message: ' + response.message);
        System.assertEquals(null, response.caseId, 'A Case Id should not be returned.');
        System.assertEquals(null, response.caseNumber, 'A Case Number should not be returned.');
    }

    // =====================================================
    // 1. OPPORTUNITY-STAGE CASE CREATION
    // =====================================================

    /**
     * @description Verifies successful Opportunity-stage support case creation.
     */
    @IsTest
    static void testCreateOpportunityCaseSuccess() {

        Contact client = getContact(CLIENT_EMAIL);
        Opportunity opportunity = createOpportunity(client);
        Map<String, Object> payload = buildPayload(client.Id);
        payload.put('opportunityId', opportunity.Id);
        setupPostRequest(JSON.serialize(payload));
        Test.startTest();
        MobileSupportCaseAPI.CaseResponse response = MobileSupportCaseAPI.createCase();
        Test.stopTest();
        System.assertEquals(true, response.success, 'Opportunity-stage case creation should succeed.');
        System.assertNotEquals(null, response.caseId, 'Case Id should be returned.');
        System.assertNotEquals(null, response.caseNumber, 'Case Number should be returned.');
        System.assertEquals(SUCCESS_MESSAGE, response.message, 'Success message mismatch.');
        Case createdCase = getCreatedCase(response.caseId);
        System.assertEquals(CASE_SUBJECT, createdCase.Subject, 'Subject mismatch.');
        System.assertEquals(CASE_DESCRIPTION, createdCase.Description, 'Description mismatch.');
        System.assertEquals('Mobile App', createdCase.Origin, 'Case Origin mismatch.');
        System.assertEquals(client.Id, createdCase.ContactId, 'Contact association mismatch.');
        System.assertEquals(opportunity.Id, createdCase.Opportunity__c, 'Opportunity association mismatch.');
        System.assertEquals(null, createdCase.Project__c, 'Project must not be populated.');
        System.assertEquals('High', createdCase.Priority, 'Priority mismatch.');
        System.assertEquals('Technical', createdCase.Type, 'Category mismatch.');
        System.assertEquals('New', createdCase.Status, 'Initial Case status should be New.');
        System.assertEquals(createdCase.CaseNumber, response.caseNumber, 'Returned Case Number mismatch.');
        Id expectedRecordTypeId = Schema.SObjectType.Case.getRecordTypeInfosByDeveloperName().get('Arelia').getRecordTypeId();
        System.assertEquals(expectedRecordTypeId, createdCase.RecordTypeId, 'Arelia Case record type should be assigned.');
    }

    // =====================================================
    // 2. PROJECT-STAGE CASE CREATION
    // =====================================================

    /**
     * @description Verifies successful Project-stage case creation with default priority.
     */
    @IsTest
    static void testCreateProjectCaseSuccess() {

        Contact client = getContact(CLIENT_EMAIL);
        Opportunity opportunity = createOpportunity(client);
        Project__c project = createProject(client, opportunity.Id);
        Map<String, Object> payload = buildPayload(client.Id);
        payload.put('projectId', project.Id);
        payload.remove('priority');
        setupPostRequest(JSON.serialize(payload));
        Test.startTest();
        MobileSupportCaseAPI.CaseResponse response = MobileSupportCaseAPI.createCase();
        Test.stopTest();
        System.assertEquals(true, response.success, 'Project-stage case creation should succeed.');
        System.assertNotEquals(null, response.caseId, 'Case Id should be returned.');
        System.assertNotEquals(null, response.caseNumber, 'Case Number should be returned.');
        System.assertEquals(SUCCESS_MESSAGE, response.message, 'Success message mismatch.');
        Case createdCase = getCreatedCase(response.caseId);
        System.assertEquals(project.Id, createdCase.Project__c, 'Project association mismatch.');
        System.assertEquals(null, createdCase.Opportunity__c, 'Opportunity must not be populated.');
        System.assertEquals(client.Id, createdCase.ContactId, 'Contact association mismatch.');
        System.assertEquals('Medium', createdCase.Priority, 'Default priority should be Medium.');
        System.assertEquals('Mobile App', createdCase.Origin, 'Case Origin mismatch.');
    }

    // =====================================================
    // 3. OTHER CATEGORY
    // =====================================================

    /**
     * @description Verifies the Other category functionality and subject trimming.
     */
    @IsTest
    static void testCreateCaseWithOtherCategory() {

        Contact client = getContact(CLIENT_EMAIL);
        Opportunity opportunity = createOpportunity(client);
        Map<String, Object> payload = buildPayload(client.Id);
        payload.put('opportunityId', opportunity.Id);
        payload.put('category', 'Other');
        payload.put('otherCategory', 'Application feedback');
        payload.put('subject', '  Application Issue  ');
        setupPostRequest(JSON.serialize(payload));
        Test.startTest();
        MobileSupportCaseAPI.CaseResponse response = MobileSupportCaseAPI.createCase();
        Test.stopTest();
        System.assertEquals(true, response.success, 'Case creation with Other category should succeed.');
        System.assertNotEquals(null, response.caseId, 'Case Id should be returned.');
        Case createdCase = getCreatedCase(response.caseId);
        System.assertEquals('Other', createdCase.Type, 'Category should be Other.');
        System.assertEquals('Application feedback', createdCase.Other_Category__c, 'Other category details mismatch.');
        System.assertEquals('Application Issue', createdCase.Subject, 'Subject should be trimmed.');
    }

    // =====================================================
    // 4. OPTIONAL CATEGORY
    // =====================================================

    /**
     * @description Verifies case creation without a category.
     */
    @IsTest
    static void testCreateCaseWithoutCategory() {

        Contact client = getContact(CLIENT_EMAIL);
        Opportunity opportunity = createOpportunity(client);
        Map<String, Object> payload = buildPayload(client.Id);
        payload.put('opportunityId', opportunity.Id);
        payload.remove('category');
        setupPostRequest(JSON.serialize(payload));
        Test.startTest();
        MobileSupportCaseAPI.CaseResponse response = MobileSupportCaseAPI.createCase();
        Test.stopTest();
        System.assertEquals(true, response.success, 'Category is optional for case creation.');
        System.assertNotEquals(null, response.caseId, 'Case Id should be returned.');
        Case createdCase = getCreatedCase(response.caseId);
        System.assertEquals(null, createdCase.Other_Category__c, 'Other category details should not be populated.');
    }

    // =====================================================
    // 5. MISSING CONTACT ID
    // =====================================================

    /**
     * @description Verifies mandatory Contact Id validation.
     */
    @IsTest
    static void testMissingContactId() {

        Map<String, Object> payload = buildPayload(null);
        MobileSupportCaseAPI.CaseResponse response = executeCaseRequest(payload);
        assertFailure(response, 'Contact Id is required.');
    }

    // =====================================================
    // 6. MISSING SUBJECT
    // =====================================================

    /**
     * @description Verifies mandatory Subject validation.
     */
    @IsTest
    static void testMissingSubject() {

        Contact client = getContact(CLIENT_EMAIL);
        Map<String, Object> payload = buildPayload(client.Id);
        payload.remove('subject');
        MobileSupportCaseAPI.CaseResponse response = executeCaseRequest(payload);
        assertFailure(response, 'Subject is required.');
    }

    // =====================================================
    // 7. INVALID CONTACT ID FORMAT
    // =====================================================

    /**
     * @description Verifies malformed Contact Id validation.
     */
    @IsTest
    static void testInvalidContactId() {

        Map<String, Object> payload = buildPayload(null);
        payload.put('contactId', 'invalid-contact-id');
        MobileSupportCaseAPI.CaseResponse response = executeCaseRequest(payload);
        assertFailureContains(response, 'Invalid id');
    }

    // =====================================================
    // 8. INCORRECT CONTACT ID OBJECT TYPE
    // =====================================================

    /**
     * @description Verifies that a non-Contact Id is rejected.
     */
    @IsTest
    static void testIncorrectContactObjectType() {

        Map<String, Object> payload = buildPayload(UserInfo.getUserId());
        MobileSupportCaseAPI.CaseResponse response = executeCaseRequest(payload);
        assertFailureContains(response, 'FIELD_INTEGRITY_EXCEPTION');
    }

    // =====================================================
    // 9. CONTACT NOT FOUND
    // =====================================================

    /**
     * @description Verifies validation for a nonexistent Contact record.
     */
    @IsTest
    static void testContactNotFound() {

        Id missingContactId = '003000000000001';
        Map<String, Object> payload = buildPayload(missingContactId);
        MobileSupportCaseAPI.CaseResponse response = executeCaseRequest(payload);
        assertFailureContains(response, 'INSUFFICIENT_ACCESS_ON_CROSS_REFERENCE_ENTITY');
    }

    // =====================================================
    // 10. NO PROJECT OR OPPORTUNITY SELECTED
    // =====================================================

    /**
     * @description Documents current behavior allowing a Case without either relationship.
     */
    @IsTest
    static void testCaseWithoutProjectOrOpportunity() {

        Contact client = getContact(CLIENT_EMAIL);
        Map<String, Object> payload = buildPayload(client.Id);
        MobileSupportCaseAPI.CaseResponse response = executeCaseRequest(payload);
        System.assertEquals(true, response.success, 'Expected current API behavior: ' + response.message);
        System.assertNotEquals(null, response.caseId, 'Case Id must be returned.');
        Case createdCase = getCreatedCase(response.caseId);
        System.assertEquals(null, createdCase.Project__c, 'Case relationship mismatch.');
        System.assertEquals(client.Id, createdCase.ContactId, 'Contact mismatch.');
        System.assertEquals(null, createdCase.Opportunity__c, 'Opportunity must be empty.');
    }

    // =====================================================
    // 11. BOTH PROJECT AND OPPORTUNITY SELECTED
    // =====================================================

    /**
     * @description Verifies that both relationships cannot be supplied in the same request.
     */
    @IsTest
    static void testBothProjectAndOpportunitySelected() {

        Contact client = getContact(CLIENT_EMAIL);
        Opportunity opportunity = createOpportunity(client);
        Project__c project = createProject(client, opportunity.Id);
        Map<String, Object> payload = buildPayload(client.Id);
        payload.put('projectId', project.Id);
        payload.put('opportunityId', opportunity.Id);
        MobileSupportCaseAPI.CaseResponse response =executeCaseRequest(payload);
        assertFailure(response, 'Select either a Project or an Opportunity.');
    }

    // =====================================================
    // 12. INVALID OPPORTUNITY ID
    // =====================================================

    /**
     * @description Verifies malformed Opportunity Id validation.
     */
    @IsTest
    static void testInvalidOpportunityId() {

        Contact client = getContact(CLIENT_EMAIL);
        Map<String, Object> payload = buildPayload(client.Id);
        payload.put('opportunityId', 'invalid-opportunity');
        MobileSupportCaseAPI.CaseResponse response = executeCaseRequest(payload);
        assertFailureContains(response, 'Invalid id');
    }

    /**
     * @description Verifies incorrect Opportunity object type.
     */
    @IsTest
    static void testIncorrectOpportunityObjectType() {

        Contact client = getContact(CLIENT_EMAIL);
        Map<String, Object> payload = buildPayload(client.Id);
        payload.put('opportunityId', client.Id);
        MobileSupportCaseAPI.CaseResponse response = executeCaseRequest(payload);
        assertFailure(response, 'The selected Opportunity is unavailable for this Contact.');
    }

    // =====================================================
    // 13. UNAUTHORIZED OPPORTUNITY
    // =====================================================

    /**
     * @description Verifies that a Contact cannot create a case against another Contact's Opportunity.
     */
    @IsTest
    static void testUnauthorizedOpportunity() {

        Contact client = getContact(CLIENT_EMAIL);
        Contact otherClient = getContact(OTHER_CLIENT_EMAIL);
        Opportunity opportunity = createOpportunity(otherClient);
        Map<String, Object> payload = buildPayload(client.Id);
        payload.put('opportunityId', opportunity.Id);
        MobileSupportCaseAPI.CaseResponse response = executeCaseRequest(payload);
        assertFailure(response, 'The selected Opportunity is unavailable ' + 'for this Contact.');
    }

    // =====================================================
    // 14. OPPORTUNITY WITH EXISTING PROJECT
    // =====================================================

    /**
     * @description Documents current behavior allowing Opportunity-stage Cases after Project creation.
     */
    @IsTest
    static void testOpportunityCaseAfterProjectCreation() {

        Contact client = getContact(CLIENT_EMAIL);
        Opportunity opportunity = createOpportunity(client);
        Project__c project = createProject(client, opportunity.Id);
        System.assertNotEquals(null, project.Id, 'Project test data must exist.');
        Map<String, Object> payload = buildPayload(client.Id);
        payload.put('opportunityId', opportunity.Id);
        MobileSupportCaseAPI.CaseResponse response = executeCaseRequest(payload);
        System.assertEquals(true, response.success, 'Expected current API behavior: ' + response.message);
        System.assertNotEquals(null, response.caseId, 'Case Id must be returned.');
        Case createdCase = getCreatedCase(response.caseId);
        System.assertEquals(opportunity.Id, createdCase.Opportunity__c, 'Case relationship mismatch.');
        System.assertEquals(client.Id, createdCase.ContactId, 'Contact mismatch.');
    }

    // =====================================================
    // 15. INVALID PROJECT ID
    // =====================================================

    /**
     * @description Verifies malformed Project Id validation.
     */
    @IsTest
    static void testInvalidProjectId() {

        Contact client = getContact(CLIENT_EMAIL);
        Map<String, Object> payload = buildPayload(client.Id);
        payload.put('projectId', 'invalid-project');
        MobileSupportCaseAPI.CaseResponse response = executeCaseRequest(payload);
        assertFailureContains(response, 'Invalid id');
    }

    /**
     * @description Verifies incorrect Project object type.
     */
    @IsTest
    static void testIncorrectProjectObjectType() {

        Contact client = getContact(CLIENT_EMAIL);
        Map<String, Object> payload = buildPayload(client.Id);
        payload.put('projectId', client.Id);
        MobileSupportCaseAPI.CaseResponse response = executeCaseRequest(payload);
        assertFailureContains(response, 'FIELD_INTEGRITY_EXCEPTION');
    }

    // =====================================================
    // 16. UNAUTHORIZED PROJECT
    // =====================================================

    /**
     * @description Documents the current lack of explicit Project ownership validation. This is a security gap, not a desired authorization rule.
     */
    @IsTest
    static void testCurrentProjectOwnershipBehavior() {

        Contact client = getContact(CLIENT_EMAIL);
        Contact otherClient = getContact(OTHER_CLIENT_EMAIL);
        Opportunity opportunity = createOpportunity(otherClient);
        Project__c project = createProject(otherClient, opportunity.Id);
        Map<String, Object> payload = buildPayload(client.Id);
        payload.put('projectId', project.Id);
        MobileSupportCaseAPI.CaseResponse response = executeCaseRequest(payload);
        System.assertEquals(true, response.success, 'Expected current API behavior: ' + response.message);
        System.assertNotEquals(null, response.caseId, 'Case Id must be returned.');
        Case createdCase = getCreatedCase(response.caseId);
        System.assertEquals(project.Id, createdCase.Project__c, 'Case relationship mismatch.');
        System.assertEquals(client.Id, createdCase.ContactId, 'Contact mismatch.');
    }

    // =====================================================
    // 17. INVALID JSON
    // =====================================================

    /**
     * @description Verifies case creation exception handling when malformed JSON is supplied.
     */
    @IsTest
    static void testCreateCaseFailure() {

        setupPostRequest('{ invalid_json: ');
        Test.startTest();
        MobileSupportCaseAPI.CaseResponse response = MobileSupportCaseAPI.createCase();
        Test.stopTest();
        assertFailureContains(response, 'Unexpected character');
    }

    // =====================================================
    // 18. EMPTY REQUEST BODY
    // =====================================================

    /**
     * @description Verifies validation for a missing request body.
     */
    @IsTest
    static void testEmptyRequestBody() {

        setupPostRequest(null);
        Test.startTest();
        MobileSupportCaseAPI.CaseResponse response = MobileSupportCaseAPI.createCase();
        Test.stopTest();
        assertFailure(response, 'Contact Id is required.');
    }

    // =====================================================
    // 19. GET CASE HISTORY
    // =====================================================

    /**
     * @description Verifies that existing Opportunity-stage and Project-stage cases remain available in case history.
     */
    @IsTest
    static void testGetCasesSuccess() {

        Contact client = getContact(CLIENT_EMAIL);
        Contact otherClient = getContact(OTHER_CLIENT_EMAIL);
        Opportunity opportunity = createOpportunity(client);

        // Create Opportunity-stage case before Project creation.

        Map<String, Object> opportunityPayload = buildPayload(client.Id);
        opportunityPayload.put('opportunityId', opportunity.Id);
        opportunityPayload.put('subject', 'Opportunity Support Case');
        setupPostRequest(JSON.serialize(opportunityPayload));
        MobileSupportCaseAPI.CaseResponse opportunityResponse = MobileSupportCaseAPI.createCase();
        System.assertEquals(true, opportunityResponse.success, 'Opportunity-stage test case creation failed.');

        // Create the corresponding Project.

        Project__c project = createProject(client, opportunity.Id);

        // Create Project-stage case.

        Map<String, Object> projectPayload = buildPayload(client.Id);
        projectPayload.put('projectId', project.Id);
        projectPayload.put('subject', 'Project Support Case');
        setupPostRequest(JSON.serialize(projectPayload));
        MobileSupportCaseAPI.CaseResponse projectResponse = MobileSupportCaseAPI.createCase();
        System.assertEquals(true, projectResponse.success, 'Project-stage test case creation failed.');

        // Create a Case belonging to another Contact.

        Opportunity otherOpportunity = createOpportunity(otherClient);
        Map<String, Object> otherPayload = buildPayload(otherClient.Id);
        otherPayload.put('opportunityId', otherOpportunity.Id);
        setupPostRequest(JSON.serialize(otherPayload));
        MobileSupportCaseAPI.CaseResponse otherResponse =  MobileSupportCaseAPI.createCase();
        System.assertEquals(true, otherResponse.success, 'Other Contact test case creation failed.');

        // Ensure deterministic history ordering.

        Test.setCreatedDate((Id) opportunityResponse.caseId, System.now().addDays(-2));
        Test.setCreatedDate((Id) projectResponse.caseId, System.now().addDays(-1));
        setupGetRequest(String.valueOf(client.Id));
        Test.startTest();
        MobileSupportCaseAPI.CaseListResponse response = MobileSupportCaseAPI.getCases();
        Test.stopTest();
        System.assertEquals(true, response.success, 'Case history retrieval should succeed.');
        System.assertEquals('Success', response.message, 'Success message mismatch.');
        System.assertEquals(2, response.cases.size(), 'Only the selected Contact cases should be returned.');
        MobileSupportCaseAPI.CaseDTO projectCase = response.cases[0];
        MobileSupportCaseAPI.CaseDTO opportunityCase = response.cases[1];
        assertProjectCaseDetails(projectCase, project, projectResponse);
        assertOpportunityCaseDetails(opportunityCase, opportunity, opportunityResponse);
    }

    /**
     * @description Verifies Project-stage Case DTO fields.
     * @param item Returned Case DTO.
     * @param project Associated Project.
     * @param creationResponse Original creation response.
     */
    private static void assertProjectCaseDetails(MobileSupportCaseAPI.CaseDTO item, Project__c project, MobileSupportCaseAPI.CaseResponse creationResponse) {

        System.assertEquals(creationResponse.caseId, item.caseId, 'Project Case Id mismatch.');
        System.assertEquals(creationResponse.caseNumber, item.caseNumber, 'Project Case Number mismatch.');
        System.assertEquals('Project Support Case', item.subject, 'Project Case subject mismatch.');
        System.assertEquals(String.valueOf(project.Id), item.projectId, 'Project Id mismatch.');
        System.assertEquals(project.Name, item.projectName, 'Project name mismatch.');
        System.assertEquals(null, item.opportunityId, 'Opportunity Id must be null.');
        System.assertEquals(null, item.opportunityName, 'Opportunity name must be null.');
        assertCommonCaseDetails(item);
    }

    /**
     * @description Verifies Opportunity-stage Case DTO fields.
     * @param item Returned Case DTO.
     * @param opportunity Associated Opportunity.
     * @param creationResponse Original creation response.
     */
    private static void assertOpportunityCaseDetails(MobileSupportCaseAPI.CaseDTO item, Opportunity opportunity, MobileSupportCaseAPI.CaseResponse creationResponse) {

        System.assertEquals(creationResponse.caseId, item.caseId, 'Opportunity Case Id mismatch.');
        System.assertEquals(creationResponse.caseNumber, item.caseNumber, 'Opportunity Case Number mismatch.');
        System.assertEquals('Opportunity Support Case', item.subject, 'Opportunity Case subject mismatch.');
        System.assertEquals(String.valueOf(opportunity.Id), item.opportunityId, 'Opportunity Id mismatch.');
        System.assertEquals(opportunity.Name, item.opportunityName, 'Opportunity name mismatch.');
        System.assertEquals(null, item.projectId, 'Project Id must be null.');
        System.assertEquals(null, item.projectName, 'Project name must be null.');
        assertCommonCaseDetails(item);
    }

    /**
     * @description Verifies common Case DTO fields.
     * @param item Returned Case DTO.
     */
    private static void assertCommonCaseDetails(MobileSupportCaseAPI.CaseDTO item) {

        System.assertEquals(CASE_DESCRIPTION, item.description, 'Case description mismatch.');
        System.assertEquals('New', item.status,'Case status mismatch.');
        System.assertEquals(false, item.isClosed, 'New Case should not be closed.');
        System.assertEquals('High', item.priority, 'Case priority mismatch.');
        System.assertEquals('Technical', item.category, 'Case category mismatch.');
        System.assertNotEquals(null, item.createdDate, 'Created Date should be populated.');
    }

    // =====================================================
    // 20. EMPTY CASE HISTORY
    // =====================================================

    /**
     * @description Verifies successful retrieval when the Contact has no support cases.
     */
    @IsTest
    static void testGetCasesEmptyHistory() {

        Contact client = getContact(CLIENT_EMAIL);
        setupGetRequest(String.valueOf(client.Id));
        Test.startTest();
        MobileSupportCaseAPI.CaseListResponse response = MobileSupportCaseAPI.getCases();
        Test.stopTest();
        System.assertEquals(true, response.success, 'An empty case history should return success.');
        System.assertEquals('Success', response.message, 'Success message mismatch.');
        System.assertEquals(0, response.cases.size(), 'Case history should be empty.');
    }

    // =====================================================
    // 21. GET CASES WITHOUT CONTACT ID
    // =====================================================

    /**
     * @description Verifies mandatory Contact Id validation for case history retrieval.
     */
    @IsTest
    static void testGetCasesMissingContactId() {

        setupGetRequest(null);
        Test.startTest();
        MobileSupportCaseAPI.CaseListResponse response = MobileSupportCaseAPI.getCases();
        Test.stopTest();
        System.assertEquals(false, response.success, 'Request without Contact Id should fail.');
        System.assertEquals('Contact Id is required.', response.message, 'Validation message mismatch.');
        System.assertEquals(0, response.cases.size(), 'No cases should be returned.');
    }

    // =====================================================
    // 22. GET CASES WITH INVALID CONTACT ID
    // =====================================================

    /**
     * @description Documents current empty-history response for a malformed Contact Id.
     */
    @IsTest
    static void testGetCasesMalformedIdEmptyHistory() {

        setupGetRequest('invalid-contact-id');
        Test.startTest();
        MobileSupportCaseAPI.CaseListResponse response = MobileSupportCaseAPI.getCases();
        Test.stopTest();
        System.assertEquals(true, response.success, 'Current GET behavior returns an empty history.');
        System.assertEquals('Success', response.message, 'Response message mismatch.');
        System.assertEquals(0, response.cases.size(), 'No cases should be returned.');
    }

    /**
     * @description Documents current empty-history response for a non-Contact Id.
     */
    @IsTest
    static void testGetCasesNonContactIdEmptyHistory() {

        setupGetRequest(String.valueOf(UserInfo.getUserId()));
        Test.startTest();
        MobileSupportCaseAPI.CaseListResponse response = MobileSupportCaseAPI.getCases();
        Test.stopTest();
        System.assertEquals(true, response.success, 'Current GET behavior returns an empty history.');
        System.assertEquals('Success', response.message, 'Response message mismatch.');
        System.assertEquals(0, response.cases.size(),'No cases should be returned.');
    }

    // =====================================================
    // 23. GET CASES EXCEPTION HANDLING
    // =====================================================

    /**
     * @description Verifies exception handling when the REST request context is unavailable.
     */
    @IsTest
    static void testGetCasesException() {

        RestContext.request = null;
        RestContext.response = new RestResponse();
        Test.startTest();
        MobileSupportCaseAPI.CaseListResponse response = MobileSupportCaseAPI.getCases();
        Test.stopTest();
        System.assertEquals(false, response.success, 'Request without REST context should fail.');
        System.assertNotEquals(null, response.message, 'Exception message must be returned.');
        System.assert(response.message.contains('null object'), 'Expected null request exception.');
        System.assertEquals(0, response.cases.size(), 'No cases should be returned.');
    }
}