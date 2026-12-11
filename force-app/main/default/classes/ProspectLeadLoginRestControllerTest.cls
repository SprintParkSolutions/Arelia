/**
 * -----------------------------------------------------------------------------
 * Class Name      : ProspectLeadLoginRestControllerTest
 * Author          : Arelia
 * Created Date    : Oct 12, 2026
 * Last Modified By: Arelia
 * Last Modified On: Oct 12, 2026
 * Description     : Test class for ProspectLeadLoginRestController.
 *                   Covers login validation, authentication,
 *                   portal account linking and converted Leads.
 * -----------------------------------------------------------------------------
 */
@IsTest
private class ProspectLeadLoginRestControllerTest {

    private static final String ENDPOINT = '/services/apexrest/registration/lead/login';
    private static final String HTTP_POST = 'POST';
    private static final String VALID_EMAIL = 'prospect.login@example.com';
    private static final String VALID_PASSWORD = 'SecurePass123';
    private static final String INVALID_PASSWORD = 'WrongPass123';
    private static final String INVALID_LOGIN_MESSAGE = 'Invalid email address or password.';
    private static final String SUCCESS_MESSAGE = 'Sign in successful.';
    private static final String UPDATED_EMAIL = 'updated.login@example.com';
    private static final String UPDATED_PASSWORD = 'UpdatedPass456';
    private static final String LOWERCASE_PASSWORD = 'securepass123';
    private static final String TEST_PHONE = '9876543210';
    private static final Integer HTTP_OK = 200;
    private static final Integer HTTP_BAD_REQUEST = 400;
    private static final Integer HTTP_UNAUTHORIZED = 401;

    /**
     * Creates a Lead owned by the running User.
     */
    private static Lead createLead(String firstNameValue, String lastNameValue, String emailValue, String passwordValue) {
        return new Lead(
            FirstName = firstNameValue,
            LastName = lastNameValue,
            Company = 'Arelia Test Company',
            Email = emailValue,
            Phone = TEST_PHONE,
            Status = getOpenLeadStatus(),
            OwnerId = UserInfo.getUserId(),
            Enter_Password__c = passwordValue,
            Project_Request_Submitted__c = false
        );
    }

    /**
     * Returns a non-converted Lead status.
     */
    private static String getOpenLeadStatus() {

        List<LeadStatus> statuses = [SELECT MasterLabel FROM LeadStatus WHERE IsConverted = false WITH SYSTEM_MODE ORDER BY SortOrder LIMIT 1];
        System.assert(!statuses.isEmpty(), 'An open Lead status must exist.');
        return statuses[0].MasterLabel;
    }

    /**
     * Returns a converted Lead status.
     */
    private static String getConvertedLeadStatus() {

        List<LeadStatus> statuses = [SELECT MasterLabel FROM LeadStatus WHERE IsConverted = true WITH SYSTEM_MODE ORDER BY SortOrder LIMIT 1];
        System.assert(!statuses.isEmpty(), 'A converted Lead status must exist.');
        return statuses[0].MasterLabel;
    }

    /**
     * Initializes the REST request and response.
     */
    private static void prepareRequest(String requestBody) {
        RestRequest requestValue = new RestRequest();
        requestValue.requestURI = ENDPOINT;
        requestValue.httpMethod = HTTP_POST;
        if (requestBody != null) {requestValue.requestBody = Blob.valueOf(requestBody);}
        RestContext.request = requestValue;
        RestContext.response = new RestResponse();
    }

    /**
     * Builds a login request.
     */
    private static String buildRequest(String emailValue, String passwordValue) {
        Map<String, Object> payload = new Map<String, Object>{'email' => emailValue, 'password' => passwordValue};
        return JSON.serialize(payload);
    }

    /**
     * Executes the REST login method.
     */
    private static ProspectLeadLoginRestController.LoginResponse executeLogin(String requestBody) {

        prepareRequest(requestBody);

        return ProspectLeadLoginRestController.loginProspect();
    }

    /**
     * Validates an unsuccessful login response.
     */
    private static void assertFailure(ProspectLeadLoginRestController.LoginResponse responseValue, Integer expectedStatus, String expectedMessage) {
        System.assertEquals(expectedStatus, RestContext.response.statusCode, 'Unexpected HTTP status.');
        System.assertEquals(false, responseValue.success, 'Login must fail.');
        System.assertEquals(expectedMessage, responseValue.message, 'Unexpected error message.');
        System.assertEquals(false, responseValue.projectSubmitted, 'Project submitted should be false.');
        System.assertEquals(null, responseValue.leadId, 'Failed login must not return a Lead Id.');
        System.assertEquals(null, responseValue.contactId, 'Failed login must not return a Contact Id.');
    }

    /**
     * Validates a successful login response.
     */
    private static void assertSuccess(ProspectLeadLoginRestController.LoginResponse responseValue, Id expectedLeadId) {
        System.assertEquals(HTTP_OK, RestContext.response.statusCode, 'Login should return HTTP 200.');
        System.assertEquals(true, responseValue.success, 'Login should succeed.');
        System.assertEquals(SUCCESS_MESSAGE, responseValue.message, 'Unexpected success message.');
        System.assertEquals(expectedLeadId, responseValue.leadId, 'Incorrect Lead Id returned.');
    }

    /**
     * Creates and converts a Lead using User ownership.
     */
    private static Database.LeadConvertResult createConvertedLead(Id leadId) {

        Database.LeadConvert conversionRequest = new Database.LeadConvert();
        conversionRequest.setLeadId(leadId);
        conversionRequest.setConvertedStatus(getConvertedLeadStatus());
        conversionRequest.setOwnerId(UserInfo.getUserId());
        Database.LeadConvertResult conversionResult = Database.convertLead(conversionRequest);
        System.assertEquals(true, conversionResult.isSuccess(), 'Lead conversion should succeed.');
        return conversionResult;
    }

    /**
     * Creates a Lead with required conversion validations.
     */
    private static Lead createConversionReadyLead(String firstNameValue, String lastNameValue) {
        Lead leadRecord = createLead(firstNameValue, lastNameValue, VALID_EMAIL, VALID_PASSWORD);
        leadRecord.Project_Request_Submitted__c = true;
        leadRecord.Site_Visit_Manager_Approval__c = true;
        leadRecord.Approval_Status__c = 'Approved';
        return leadRecord;
    }

    /**
     * Verifies successful login for an unconverted Lead.
     */
    @IsTest
    static void validLoginReturns200() {

        Lead leadRecord = createLead('Arelia', 'Client', VALID_EMAIL, VALID_PASSWORD);
        insert as system leadRecord;
        Test.startTest();
        ProspectLeadLoginRestController.LoginResponse responseValue = executeLogin(buildRequest(VALID_EMAIL, VALID_PASSWORD));
        Test.stopTest();
        assertSuccess(responseValue, leadRecord.Id);
        System.assertEquals('Arelia Client', responseValue.fullName, 'Unexpected fullName in login response.');
        System.assertEquals(VALID_EMAIL, responseValue.email, 'Unexpected email in login response.');
        System.assertEquals(TEST_PHONE, responseValue.phone, 'Unexpected phone in login response.');
        System.assertEquals(null, responseValue.contactId, 'Unexpected contactId in login response.');
        System.assertEquals(false, responseValue.projectSubmitted, 'Unexpected projectSubmitted in login response.');
    }

    /**
     * Verifies successful login with a submitted project.
     */
    @IsTest
    static void submittedProjectReturnsTrue() {

        Lead leadRecord = createLead('Project', 'Client', VALID_EMAIL, VALID_PASSWORD);
        leadRecord.Project_Request_Submitted__c = true;
        insert as system leadRecord;
        Test.startTest();
        ProspectLeadLoginRestController.LoginResponse responseValue = executeLogin(buildRequest(VALID_EMAIL, VALID_PASSWORD));
        Test.stopTest();
        assertSuccess(responseValue, leadRecord.Id);
        System.assertEquals(true, responseValue.projectSubmitted, 'Project submitted should be true.');
    }

    /**
     * Verifies email trimming and case normalization.
     */
    @IsTest
    static void mixedCaseEmailReturns200() {

        Lead leadRecord = createLead('Email', 'Client', VALID_EMAIL, VALID_PASSWORD);
        insert as system leadRecord;
        Test.startTest();
        ProspectLeadLoginRestController.LoginResponse responseValue = executeLogin(buildRequest('  PROSPECT.LOGIN@EXAMPLE.COM  ', VALID_PASSWORD));
        Test.stopTest();
        assertSuccess(responseValue, leadRecord.Id);
    }

    /**
     * Verifies missing request body.
     */
    @IsTest
    static void missingBodyReturns400() {

        Test.startTest();
        ProspectLeadLoginRestController.LoginResponse responseValue = executeLogin(null);
        Test.stopTest();
        assertFailure(responseValue, HTTP_BAD_REQUEST, 'Request body is required.');
    }

    /**
     * Verifies empty request body.
     */
    @IsTest
    static void emptyBodyReturns400() {

        Test.startTest();
        ProspectLeadLoginRestController.LoginResponse responseValue = executeLogin('');
        Test.stopTest();
        assertFailure(responseValue, HTTP_BAD_REQUEST, 'Request body is required.');
    }

    /**
     * Verifies whitespace-only request body.
     */
    @IsTest
    static void whitespaceBodyReturns400() {

        Test.startTest();
        ProspectLeadLoginRestController.LoginResponse responseValue = executeLogin('   ');
        Test.stopTest();
        assertFailure(responseValue, HTTP_BAD_REQUEST, 'Request body is required.');
    }

    /**
     * Verifies missing email attribute.
     */
    @IsTest
    static void missingEmailReturns400() {

        Test.startTest();
        ProspectLeadLoginRestController.LoginResponse responseValue = executeLogin('{"password":"SecurePass123"}');
        Test.stopTest();
        assertFailure(responseValue, HTTP_BAD_REQUEST, 'Email address is required.');
    }

    /**
     * Verifies null email attribute.
     */
    @IsTest
    static void nullEmailReturns400() {

        Test.startTest();
        ProspectLeadLoginRestController.LoginResponse responseValue = executeLogin('{"email":null,"password":"SecurePass123"}');
        Test.stopTest();
        assertFailure(responseValue, HTTP_BAD_REQUEST, 'Email address is required.');
    }

    /**
     * Verifies blank email attribute.
     */
    @IsTest
    static void blankEmailReturns400() {

        Test.startTest();
        ProspectLeadLoginRestController.LoginResponse responseValue = executeLogin(buildRequest('   ', VALID_PASSWORD));
        Test.stopTest();
        assertFailure(responseValue, HTTP_BAD_REQUEST, 'Email address is required.');
    }

    /**
     * Verifies literal null email string.
     */
    @IsTest
    static void literalNullEmailReturns400() {

        Test.startTest();
        ProspectLeadLoginRestController.LoginResponse responseValue = executeLogin(buildRequest('null', VALID_PASSWORD));
        Test.stopTest();
        assertFailure(responseValue, HTTP_BAD_REQUEST, 'Email address is required.');
    }

    /**
     * Verifies invalid email format.
     */
    @IsTest
    static void invalidEmailReturns400() {

        Test.startTest();
        ProspectLeadLoginRestController.LoginResponse responseValue = executeLogin(buildRequest('invalid-email', VALID_PASSWORD));
        Test.stopTest();
        assertFailure(responseValue, HTTP_BAD_REQUEST, 'Please enter a valid email address.');
    }

    /**
     * Verifies invalid email domain.
     */
    @IsTest
    static void invalidDomainReturns400() {

        Test.startTest();
        ProspectLeadLoginRestController.LoginResponse responseValue = executeLogin(buildRequest('prospect@example', VALID_PASSWORD));
        Test.stopTest();
        assertFailure(responseValue, HTTP_BAD_REQUEST, 'Please enter a valid email address.');
    }

    /**
     * Verifies missing password.
     */
    @IsTest
    static void missingPasswordReturns400() {

        Test.startTest();
        ProspectLeadLoginRestController.LoginResponse responseValue = executeLogin('{"email":"prospect.login@example.com"}');
        Test.stopTest();
        assertFailure(responseValue, HTTP_BAD_REQUEST, 'Password is required.');
    }

    /**
     * Verifies null password.
     */
    @IsTest
    static void nullPasswordReturns400() {

        Test.startTest();
        ProspectLeadLoginRestController.LoginResponse responseValue = executeLogin('{"email":"prospect.login@example.com",' + '"password":null}');
        Test.stopTest();
        assertFailure(responseValue, HTTP_BAD_REQUEST, 'Password is required.');
    }

    /**
     * Verifies blank password.
     */
    @IsTest
    static void blankPasswordReturns400() {

        Test.startTest();
        ProspectLeadLoginRestController.LoginResponse responseValue = executeLogin(buildRequest(VALID_EMAIL, '   '));
        Test.stopTest();
        assertFailure(responseValue, HTTP_BAD_REQUEST, 'Password is required.');
    }

    /**
     * Verifies incorrect password.
     */
    @IsTest
    static void wrongPasswordReturns401() {

        Lead leadRecord = createLead('Wrong', 'Password', VALID_EMAIL, VALID_PASSWORD);
        insert as system leadRecord;
        Test.startTest();
        ProspectLeadLoginRestController.LoginResponse responseValue = executeLogin(buildRequest(VALID_EMAIL, INVALID_PASSWORD));
        Test.stopTest();
        assertFailure(responseValue, HTTP_UNAUTHORIZED, INVALID_LOGIN_MESSAGE);
    }

    /**
     * Verifies an unknown email address.
     */
    @IsTest
    static void unknownEmailReturns401() {

        Test.startTest();
        ProspectLeadLoginRestController.LoginResponse responseValue = executeLogin(buildRequest('unknown@example.com', VALID_PASSWORD));
        Test.stopTest();
        assertFailure(responseValue, HTTP_UNAUTHORIZED, INVALID_LOGIN_MESSAGE);
    }

    /**
     * Verifies rejected login for a case-only password mismatch.
     */
    @IsTest
    static void incorrectPasswordReturns401() {

        Lead leadRecord = createLead('Case', 'Sensitive', VALID_EMAIL, VALID_PASSWORD);
        insert as system leadRecord;
        Test.startTest();
        ProspectLeadLoginRestController.LoginResponse responseValue = executeLogin(buildRequest(VALID_EMAIL, LOWERCASE_PASSWORD));
        Test.stopTest();
        assertFailure(responseValue, HTTP_UNAUTHORIZED, INVALID_LOGIN_MESSAGE);
    }

    /**
     * Verifies correct Lead selection for duplicate emails.
     */
    @IsTest
    static void duplicateEmailMatchesPassword() {

        Lead firstLead = createLead('First', 'Client', VALID_EMAIL, 'FirstPass123');
        Lead secondLead = createLead('Second', 'Client', VALID_EMAIL, 'SecondPass123');
        insert as system new List<Lead>{firstLead, secondLead};
        Test.startTest();
        ProspectLeadLoginRestController.LoginResponse responseValue = executeLogin(buildRequest(VALID_EMAIL, 'SecondPass123'));
        Test.stopTest();
        assertSuccess(responseValue, secondLead.Id);
        System.assertEquals('Second Client', responseValue.fullName, 'Unexpected fullName in login response.');
    }

    /**
     * Verifies null JSON payload handling.
     */
    @IsTest
    static void nullJsonPayloadReturns400() {

        Test.startTest();
        ProspectLeadLoginRestController.LoginResponse responseValue = executeLogin('null');
        Test.stopTest();
        assertFailure(responseValue, HTTP_BAD_REQUEST, 'Email address is required.');
    }

    /**
     * Verifies malformed JSON handling.
     */
    @IsTest
    static void malformedJsonReturns400() {

        Test.startTest();
        ProspectLeadLoginRestController.LoginResponse responseValue = executeLogin('{"email":');
        Test.stopTest();
        assertFailure(responseValue, HTTP_BAD_REQUEST, 'Invalid request format.');
    }

    /**
     * Verifies empty JSON handling.
     */
    @IsTest
    static void emptyJsonReturns400() {

        Test.startTest();
        ProspectLeadLoginRestController.LoginResponse responseValue = executeLogin('{}');
        Test.stopTest();
        assertFailure(responseValue, HTTP_BAD_REQUEST, 'Email address is required.');
    }

    /**
     * Verifies portal account identity resolution.
     */
    @IsTest
    static void portalAccountKeyReturnsOriginalLead() {

        Lead originalLead = createLead('Original', 'Client', VALID_EMAIL, VALID_PASSWORD);
        insert as system originalLead;
        Lead additionalLead = createLead('Additional', 'Client', VALID_EMAIL, VALID_PASSWORD);
        additionalLead.Portal_Account_Key__c = String.valueOf(originalLead.Id);
        insert as system additionalLead;
        Test.setCreatedDate(originalLead.Id, System.now().addDays(-1));
        Test.startTest();
        ProspectLeadLoginRestController.LoginResponse responseValue = executeLogin(buildRequest(VALID_EMAIL, VALID_PASSWORD));
        Test.stopTest();
        assertSuccess(responseValue, originalLead.Id);
        System.assertEquals('Original Client', responseValue.fullName, 'Unexpected fullName in login response.');
    }

    /**
     * Verifies mismatched account credentials do not replace the authenticated Lead.
     */
    @IsTest
    static void invalidPortalAccountKeepsMatchedLead() {

        Lead originalLead = createLead('Original', 'Client', VALID_EMAIL, 'OriginalPass123');
        insert as system originalLead;
        Lead additionalLead = createLead('Additional', 'Client', VALID_EMAIL, VALID_PASSWORD);
        additionalLead.Portal_Account_Key__c = String.valueOf(originalLead.Id);
        insert as system additionalLead;
        Test.startTest();
        ProspectLeadLoginRestController.LoginResponse responseValue = executeLogin(buildRequest(VALID_EMAIL, VALID_PASSWORD));
        Test.stopTest();
        assertSuccess(responseValue, additionalLead.Id);
        System.assertEquals('Additional Client', responseValue.fullName, 'Unexpected fullName in login response.');
    }

    /**
     * Verifies unmatched account email does not replace the authenticated Lead.
     */
    @IsTest
    static void differentAccountEmailKeepsMatchedLead() {

        Lead originalLead = createLead('Original', 'Client', 'original@example.com', VALID_PASSWORD);
        insert as system originalLead;
        Lead additionalLead = createLead('Additional', 'Client', VALID_EMAIL, VALID_PASSWORD);
        additionalLead.Portal_Account_Key__c = String.valueOf(originalLead.Id);
        insert as system additionalLead;
        Test.startTest();
        ProspectLeadLoginRestController.LoginResponse responseValue = executeLogin(buildRequest(VALID_EMAIL, VALID_PASSWORD));
        Test.stopTest();
        assertSuccess(responseValue, additionalLead.Id);
    }

    /**
     * Verifies authentication through converted Contact.
     */
    @IsTest
    static void convertedLeadLoginReturns200() {

        Lead leadRecord = createConversionReadyLead('Converted', 'Client');
        insert as system leadRecord;
        Database.LeadConvertResult conversionResult = createConvertedLead(leadRecord.Id);
        Id contactId = conversionResult.getContactId();
        Contact contactRecord = [SELECT Id, FirstName, LastName, Email, Phone, Password__c FROM Contact WHERE Id = :contactId WITH SYSTEM_MODE LIMIT 1];
        contactRecord.Password__c = VALID_PASSWORD;
        update as system contactRecord;
        Test.startTest();
        ProspectLeadLoginRestController.LoginResponse responseValue = executeLogin(buildRequest(VALID_EMAIL, VALID_PASSWORD));
        Test.stopTest();
        assertSuccess(responseValue, leadRecord.Id);
        System.assertEquals(contactId, responseValue.contactId, 'Converted Contact Id should match.');
        System.assertEquals('Converted Client', responseValue.fullName, 'Unexpected fullName in login response.');
        System.assertEquals(VALID_EMAIL, responseValue.email, 'Unexpected email in login response.');
        System.assertEquals(true, responseValue.projectSubmitted, 'Unexpected projectSubmitted in login response.');
    }

    /**
     * Verifies converted Contact password matching is case-sensitive.
     */
    @IsTest
    static void convertedPasswordMismatchReturns401() {

        Lead leadRecord = createConversionReadyLead('Converted', 'Password');
        insert as system leadRecord;
        Database.LeadConvertResult conversionResult = createConvertedLead(leadRecord.Id);
        Contact contactRecord = new Contact(Id = conversionResult.getContactId(), Password__c = VALID_PASSWORD);
        update as system contactRecord;
        Test.startTest();
        ProspectLeadLoginRestController.LoginResponse responseValue = executeLogin(buildRequest(VALID_EMAIL, LOWERCASE_PASSWORD));
        Test.stopTest();
        assertFailure(responseValue, HTTP_UNAUTHORIZED, INVALID_LOGIN_MESSAGE);
    }

    /** Creates a converted Lead with explicitly initialized Contact credentials. */
    private static Database.LeadConvertResult createAuthenticatedConvertedLead() {
        Lead leadRecord = createConversionReadyLead('Converted', 'Client');
        insert as system leadRecord;
        Database.LeadConvertResult result = createConvertedLead(leadRecord.Id);
        update as system new Contact(Id = result.getContactId(), Email = VALID_EMAIL, Password__c = VALID_PASSWORD);
        return result;
    }

    /** Verifies that the Contact profile is authoritative after conversion. */
    @IsTest
    static void updatedContactCredentialsReturn200() {
        Database.LeadConvertResult leadRecord = createAuthenticatedConvertedLead();
        update as system new Contact(
            Id = leadRecord.getContactId(),
            FirstName = 'Updated',
            LastName = 'Customer',
            Email = UPDATED_EMAIL,
            Phone = '9123456780',
            Password__c = UPDATED_PASSWORD
        );

        Test.startTest();
        ProspectLeadLoginRestController.LoginResponse responseValue = executeLogin(buildRequest(UPDATED_EMAIL, UPDATED_PASSWORD));
        Test.stopTest();
        assertSuccess(responseValue, leadRecord.getLeadId());
        System.assertEquals(leadRecord.getContactId(), responseValue.contactId, 'Contact identity must come from the conversion link.');
        System.assertEquals('Updated Customer', responseValue.fullName, 'Name must come from the Contact.');
        System.assertEquals(UPDATED_EMAIL, responseValue.email, 'Email must come from the Contact.');
        System.assertEquals('9123456780', responseValue.phone, 'Phone must come from the Contact.');
        System.assertEquals(true, responseValue.projectSubmitted, 'Project submission must still come from the Lead.');
    }

    /** Verifies that the previous Lead password cannot authenticate after conversion. */
    @IsTest
    static void staleLeadPasswordReturns401() {
        Database.LeadConvertResult leadRecord = createAuthenticatedConvertedLead();
        update as system new Contact(Id = leadRecord.getContactId(), Password__c = UPDATED_PASSWORD);
        Test.startTest();
        ProspectLeadLoginRestController.LoginResponse responseValue = executeLogin(buildRequest(VALID_EMAIL, VALID_PASSWORD));
        Test.stopTest();
        assertFailure(responseValue, HTTP_UNAUTHORIZED, INVALID_LOGIN_MESSAGE);
    }

    /** Verifies that an old Lead email cannot authenticate after conversion. */
    @IsTest
    static void staleLeadEmailReturns401() {
        Database.LeadConvertResult leadRecord = createAuthenticatedConvertedLead();
        update as system new Contact(Id = leadRecord.getContactId(), Email = UPDATED_EMAIL);
        Test.startTest();
        ProspectLeadLoginRestController.LoginResponse responseValue = executeLogin(buildRequest(VALID_EMAIL, VALID_PASSWORD));
        Test.stopTest();
        assertFailure(responseValue, HTTP_UNAUTHORIZED, INVALID_LOGIN_MESSAGE);
    }

    /** Verifies that an unrelated Contact cannot authenticate a converted Lead. */
    @IsTest
    static void unrelatedContactReturns401() {
        Database.LeadConvertResult leadRecord = createAuthenticatedConvertedLead();
        update as system new Contact(Id = leadRecord.getContactId(), Password__c = UPDATED_PASSWORD);
        insert as system new Contact(LastName = 'Unrelated', Email = VALID_EMAIL, Password__c = VALID_PASSWORD);
        Test.startTest();
        ProspectLeadLoginRestController.LoginResponse responseValue = executeLogin(buildRequest(VALID_EMAIL, VALID_PASSWORD));
        Test.stopTest();
        assertFailure(responseValue, HTTP_UNAUTHORIZED, INVALID_LOGIN_MESSAGE);
    }

    /**
    * @description Verifies that an authenticated converted account retains its original portal identity and Contact access when an additional project is created.
    */
    @IsTest
    static void convertedPortalAccountReturnsOriginal() {

        // Create the original Lead within this test method.
        Lead originalLead = createConversionReadyLead('Converted', 'Client');

        insert as system originalLead;

        // Set the creation date BEFORE Lead conversion.
        Test.setCreatedDate(originalLead.Id, System.now().addDays(-1));

        // Convert the test Lead.
        Database.LeadConvertResult conversionResult = createConvertedLead(originalLead.Id);
        Id contactId = conversionResult.getContactId();
        System.assertNotEquals(null, contactId, 'Lead conversion must create a Contact.');

        // Initialize the converted Contact credentials.
        Contact contactRecord = new Contact(Id = contactId, Email = VALID_EMAIL, Password__c = VALID_PASSWORD);
        update as system contactRecord;

        // Create an additional project linked to the original Lead.
        Lead additionalLead = createLead('Additional', 'Project', VALID_EMAIL, VALID_PASSWORD);
        additionalLead.Portal_Account_Key__c = String.valueOf(originalLead.Id);
        insert as system additionalLead;
        Test.startTest();
        ProspectLeadLoginRestController.LoginResponse responseValue = executeLogin(buildRequest(VALID_EMAIL, VALID_PASSWORD));
        Test.stopTest();

        // Verify that the original Lead identity is retained.
        assertSuccess(responseValue, originalLead.Id);
        System.assertEquals(contactId, responseValue.contactId, 'Additional project must retain authenticated Contact access.');
        System.assertEquals(true, responseValue.projectSubmitted, 'Original Lead project submission must be returned.');
        System.assertEquals('Converted Client', responseValue.fullName, 'Full name must come from the converted Contact.');
        System.assertEquals(VALID_EMAIL, responseValue.email, 'Email must come from the converted Contact.');
    }

    /** Verifies that a portal link cannot grant access to an unauthenticated Contact. */
    @IsTest
    static void unauthenticatedPortalAccountKeepsLead() {
        Database.LeadConvertResult originalLead = createAuthenticatedConvertedLead();
        update as system new Contact(Id = originalLead.getContactId(), Password__c = UPDATED_PASSWORD);
        Lead additionalLead = createLead('Additional', 'Project', VALID_EMAIL, VALID_PASSWORD);
        additionalLead.Portal_Account_Key__c = String.valueOf(originalLead.getLeadId());
        insert as system additionalLead;
        Test.startTest();
        ProspectLeadLoginRestController.LoginResponse responseValue = executeLogin(buildRequest(VALID_EMAIL, VALID_PASSWORD));
        Test.stopTest();
        assertSuccess(responseValue, additionalLead.Id);
        System.assertEquals(null, responseValue.contactId, 'Unauthenticated converted Contact must not be exposed.');
    }

    /** Verifies exact password matching when SOQL returns case-insensitive matches. */
    @IsTest
    static void duplicateEmailMatchesExactPasswordCase() {
        Lead exactLead = createLead('Exact', 'Client', VALID_EMAIL, VALID_PASSWORD);
        Lead otherLead = createLead('Other', 'Client', VALID_EMAIL, LOWERCASE_PASSWORD);
        insert as system new List<Lead>{exactLead, otherLead};
        Test.setCreatedDate(exactLead.Id, System.now().addDays(-1));
        Test.startTest();
        ProspectLeadLoginRestController.LoginResponse responseValue = executeLogin(buildRequest(VALID_EMAIL, VALID_PASSWORD));
        Test.stopTest();
        assertSuccess(responseValue, exactLead.Id);
        System.assertEquals(null, responseValue.contactId, 'Unconverted Lead must not return a Contact Id.');
    }

    /** Verifies request validation when the REST request itself is absent. */
    @IsTest
    static void missingRequestReturns400() {
        RestContext.request = null;
        RestContext.response = new RestResponse();
        Test.startTest();
        ProspectLeadLoginRestController.LoginResponse responseValue = ProspectLeadLoginRestController.loginProspect();
        Test.stopTest();
        assertFailure(responseValue, HTTP_BAD_REQUEST, 'Request body is required.');
    }

    /** Verifies rejection of the literal null password string. */
    @IsTest
    static void literalNullPasswordReturns400() {
        Test.startTest();
        ProspectLeadLoginRestController.LoginResponse responseValue = executeLogin(buildRequest(VALID_EMAIL, 'null'));
        Test.stopTest();
        assertFailure(responseValue, HTTP_BAD_REQUEST, 'Password is required.');
    }
}