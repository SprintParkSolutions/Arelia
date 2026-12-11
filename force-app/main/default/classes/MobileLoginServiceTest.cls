/**
 * @description Test class for MobileLoginService.
 * Covers request validation, authentication, case-sensitive
 * password matching, duplicate Contact handling, project-based
 * Contact selection, matching Contact limits and response initialization.
 */
@IsTest(SeeAllData=false)
private class MobileLoginServiceTest {

    private static final String ENDPOINT = '/services/apexrest/mobileLogin/';
    private static final String VALID_PASSWORD = 'Password123';
    private static final String INVALID_PASSWORD = 'WrongPassword';
    private static final String LOWERCASE_PASSWORD = 'password123';
    private static final String VALID_EMAIL = 'success@example.com';
    private static final String SUCCESS_MESSAGE = 'Login Successful';
    private static final String INVALID_LOGIN_MESSAGE = 'Invalid Username or Password';
    private static final String REQUIRED_FIELDS_MESSAGE = 'Username and password are required.';
    private static final String SUPPORT_MESSAGE = 'Please contact support to access your account.';
    private static final Integer MAX_MATCHING_CONTACTS = 500;

    /**
     * @description Builds an isolated Contact test record.
     */
    private static Contact buildContactRecord(String firstName, String lastName, String email, String password) {
        Contact contactRecord = new Contact(
            FirstName = firstName,
            LastName = lastName,
            Email = email,
            Password__c = password
        );

        return contactRecord;
    }

    /**
     * @description Creates and inserts a Contact test record.
     */
    private static Contact createContactRecord(String firstName, String lastName, String email, String password) {
        Contact contactRecord = buildContactRecord(firstName, lastName, email, password);
        insertContacts(new List<Contact>{contactRecord});
        return contactRecord;
    }

    /**
     * @description Inserts test Contacts using operation-level duplicate options.
     */
    private static void insertContacts(List<Contact> contacts) {
        Database.DMLOptions options = new Database.DMLOptions();
        options.DuplicateRuleHeader.allowSave = true;
        options.optAllOrNone = true;
        List<Database.SaveResult> results = Database.insert(contacts, options, AccessLevel.SYSTEM_MODE);

        for (Database.SaveResult result : results) {
            System.assertEquals(true, result.isSuccess(), 'Every test Contact must be inserted successfully.');
        }
    }

    /**
     * @description Resolves an active Project status from field metadata.
     */
    private static String getProjectStatus() {
        String fallbackStatus;
        String defaultStatus;
        for (Schema.PicklistEntry entry : Project__c.Status__c.getDescribe().getPicklistValues()) {
            if (entry.isActive() && entry.getValue() != 'Active') {
                if (entry.getValue() == 'Not Started') {
                    return entry.getValue();
                }
                if (entry.isDefaultValue()) {
                    defaultStatus = entry.getValue();
                }
                if (fallbackStatus == null) {
                    fallbackStatus = entry.getValue();
                }
            }
        }
        String status = defaultStatus == null ? fallbackStatus : defaultStatus;
        System.assertNotEquals(null, status, 'Configure a valid initial Project status for the test fixture.');
        return status;
    }

    /**
     * @description Builds a Project associated with a test Contact.
     */
    private static Project__c buildProjectRecord(String projectName, Id contactId) {
        return new Project__c(
            Name = projectName,
            Client__c = contactId,
            Status__c = getProjectStatus()
        );
    }

    /**
     * @description Verifies persisted Project associations for a test Contact.
     */
    private static void assertProjectCount(Id contactId, Integer expectedCount) {
        Integer actualCount = [
            SELECT COUNT()
            FROM Project__c
            WHERE Client__c = :contactId
            WITH SYSTEM_MODE
        ];
        System.assertEquals(expectedCount, actualCount, 'Persisted Project count must match the test fixture.');
    }

    /**
     * @description Builds the login request JSON.
     */
    private static String buildRequest(String username, String password) {
        return JSON.serialize(new Map<String, Object>{'username' => username, 'password' => password});
    }

    /**
     * @description Initializes REST request and response.
     */
    private static void prepareRequest(String requestBody) {
        RestRequest requestValue = new RestRequest();
        requestValue.requestURI = ENDPOINT;
        requestValue.httpMethod = 'POST';
        requestValue.addHeader('Content-Type', 'application/json');
        if (requestBody != null) {requestValue.requestBody = Blob.valueOf(requestBody);}
        RestContext.request = requestValue;
        RestContext.response = new RestResponse();
    }

    /**
     * @description Executes the Mobile Login REST API.
     */
    private static MobileLoginService.LoginResponse callLogin(String requestBody) {
        prepareRequest(requestBody);
        return MobileLoginService.login();
    }

    /**
     * @description Validates a successful login response.
     */
    private static void assertSuccessfulLogin(
        MobileLoginService.LoginResponse responseValue, Id expectedContactId, String expectedName) {
        System.assertEquals(true, responseValue.success, 'Login must succeed.');
        System.assertEquals(SUCCESS_MESSAGE, responseValue.message, 'Unexpected successful login message.');
        System.assertEquals(String.valueOf(expectedContactId), responseValue.contactId, 'Incorrect Contact Id returned.');
        System.assertEquals(expectedName, responseValue.name, 'Incorrect Contact name returned.');
    }

    /**
     * @description Validates an unsuccessful login response.
     */
    private static void assertFailedLogin(MobileLoginService.LoginResponse responseValue, String expectedMessage) {
        System.assertEquals(false, responseValue.success, 'Login must fail.');
        System.assertEquals(expectedMessage, responseValue.message, 'Unexpected failed login message.');
        System.assertEquals(null, responseValue.contactId, 'Failed login must not return a Contact Id.');
        System.assertEquals(null, responseValue.name, 'Failed login must not return a Contact name.');
    }

    /**
     * @description Verifies successful login with valid credentials.
     */
    @IsTest
    static void testLoginSuccess() {

        Contact contactRecord = createContactRecord('Test', 'User', VALID_EMAIL, VALID_PASSWORD);
        String requestBody = buildRequest(VALID_EMAIL, VALID_PASSWORD);
        Test.startTest();
        MobileLoginService.LoginResponse responseValue = callLogin(requestBody);
        Test.stopTest();
        assertSuccessfulLogin(responseValue, contactRecord.Id, 'Test User');
    }

    /**
     * @description Verifies name formatting without a first name.
     */
    @IsTest
    static void testLoginWithBlankFirstName() {

        String email = 'lastname@example.com';
        Contact contactRecord = createContactRecord(null, 'OnlyLastName', email, VALID_PASSWORD);
        Test.startTest();
        MobileLoginService.LoginResponse responseValue = callLogin(buildRequest(email, VALID_PASSWORD));
        Test.stopTest();
        assertSuccessfulLogin(responseValue, contactRecord.Id, 'OnlyLastName');
    }

    /**
     * @description Verifies login failure for an incorrect password.
     */
    @IsTest
    static void testLoginInvalidPassword() {

        String email = 'invalidpassword@example.com';
        createContactRecord('Test', 'User', email, VALID_PASSWORD);
        Test.startTest();
        MobileLoginService.LoginResponse responseValue = callLogin(buildRequest(email, INVALID_PASSWORD));
        Test.stopTest();
        assertFailedLogin(responseValue, INVALID_LOGIN_MESSAGE);
    }

    /**
     * @description Verifies login failure for an unknown Contact.
     */
    @IsTest
    static void testLoginUserNotFound() {

        Test.startTest();
        MobileLoginService.LoginResponse responseValue = callLogin(buildRequest('notfound@example.com', VALID_PASSWORD));
        Test.stopTest();
        assertFailedLogin(responseValue, INVALID_LOGIN_MESSAGE);
    }

    /**
     * @description Verifies validation when both credentials are absent.
     */
    @IsTest
    static void testLoginMissingUsernameAndPassword() {

        String requestBody = JSON.serialize(new Map<String, Object>());
        Test.startTest();
        MobileLoginService.LoginResponse responseValue = callLogin(requestBody);
        Test.stopTest();
        assertFailedLogin(responseValue, REQUIRED_FIELDS_MESSAGE);
    }

    /**
     * @description Verifies validation when username is missing.
     */
    @IsTest
    static void testLoginMissingUsername() {

        String requestBody = JSON.serialize(new Map<String, Object>{'password' => VALID_PASSWORD});
        Test.startTest();
        MobileLoginService.LoginResponse responseValue = callLogin(requestBody);
        Test.stopTest();
        assertFailedLogin(responseValue, REQUIRED_FIELDS_MESSAGE);
    }

    /**
     * @description Verifies validation when password is missing.
     */
    @IsTest
    static void testLoginMissingPassword() {

        String requestBody = JSON.serialize(new Map<String, Object>{'username' => VALID_EMAIL});
        Test.startTest();
        MobileLoginService.LoginResponse responseValue = callLogin(requestBody);
        Test.stopTest();
        assertFailedLogin(responseValue, REQUIRED_FIELDS_MESSAGE);
    }

    /**
     * @description Verifies validation for a null request body.
     */
    @IsTest
    static void testLoginBlankRequestBody() {

        Test.startTest();
        MobileLoginService.LoginResponse responseValue = callLogin(null);
        Test.stopTest();
        assertFailedLogin(responseValue, REQUIRED_FIELDS_MESSAGE);
    }

    /**
     * @description Verifies validation for an empty request body.
     */
    @IsTest
    static void testLoginEmptyRequestBody() {

        Test.startTest();
        MobileLoginService.LoginResponse responseValue = callLogin('');
        Test.stopTest();
        assertFailedLogin(responseValue, REQUIRED_FIELDS_MESSAGE);
    }

    /**
     * @description Verifies validation for whitespace-only credentials.
     */
    @IsTest
    static void testLoginBlankCredentials() {

        Test.startTest();
        MobileLoginService.LoginResponse responseValue = callLogin(buildRequest('   ', '   '));
        Test.stopTest();
        assertFailedLogin(responseValue, REQUIRED_FIELDS_MESSAGE);
    }

    /**
     * @description Verifies malformed JSON exception handling.
     */
    @IsTest
    static void testLoginInvalidJsonException() {

        Boolean exceptionThrown = false;
        prepareRequest('{ invalid json');
        Test.startTest();

        try {MobileLoginService.login();} catch (JSONException exceptionValue) {
            exceptionThrown = true;
        }

        Test.stopTest();
        System.assertEquals(true, exceptionThrown, 'Malformed JSON must throw a JSONException.');
    }

    /**
     * @description Verifies exact case-sensitive password authentication.
     */
    @IsTest
    static void testLoginPasswordCaseMismatch() {

        Contact contactRecord = createContactRecord('Case', 'Sensitive', VALID_EMAIL, VALID_PASSWORD);
        List<Contact> matchingContacts = [SELECT Id, Password__c FROM Contact WHERE Id = :contactRecord.Id AND Email = :VALID_EMAIL AND Password__c = :LOWERCASE_PASSWORD WITH SYSTEM_MODE];
        System.assertEquals(1, matchingContacts.size(), 'SOQL must return the case-insensitive password candidate.');
        System.assertEquals(true, matchingContacts[0].Password__c.equals(VALID_PASSWORD), 'Stored password must retain its original case.');
        System.assertEquals(false, matchingContacts[0].Password__c.equals(LOWERCASE_PASSWORD), 'The candidate must fail exact password comparison.');
        Test.startTest();
        MobileLoginService.LoginResponse responseValue = callLogin(buildRequest(VALID_EMAIL, LOWERCASE_PASSWORD));
        Test.stopTest();
        assertFailedLogin(responseValue, INVALID_LOGIN_MESSAGE);
    }

    /**
     * @description Verifies Contact selection when duplicate emails have different passwords.
     */
    @IsTest
    static void testLoginDuplicateEmailDifferentPasswords() {

        Contact firstContact = buildContactRecord('First', 'Client', VALID_EMAIL, VALID_PASSWORD);
        Contact secondContact = buildContactRecord('Second', 'Client', VALID_EMAIL, INVALID_PASSWORD);
        insertContacts(new List<Contact>{firstContact, secondContact});
        Test.startTest();
        MobileLoginService.LoginResponse responseValue = callLogin(buildRequest(VALID_EMAIL, VALID_PASSWORD));
        Test.stopTest();
        assertSuccessfulLogin(responseValue, firstContact.Id, 'First Client');
    }

    /**
     * @description Verifies that only the Contact with the exact password case is authenticated.
     */
    @IsTest
    static void testLoginDuplicateEmailPasswordCase() {

        Contact exactContact = buildContactRecord('Exact', 'Client', VALID_EMAIL, VALID_PASSWORD);
        Contact differentCaseContact = buildContactRecord('Different', 'Client', VALID_EMAIL, LOWERCASE_PASSWORD);
        insertContacts(new List<Contact>{exactContact, differentCaseContact});
        Test.startTest();
        MobileLoginService.LoginResponse responseValue = callLogin(buildRequest(VALID_EMAIL, VALID_PASSWORD));
        Test.stopTest();
        assertSuccessfulLogin(responseValue, exactContact.Id, 'Exact Client');
    }

    /**
     * @description Verifies that the initially selected Contact can be replaced by another Contact with a higher project count.
     */
    @IsTest
    static void testLoginSelectsContactWithMostProjects() {

        Contact firstContact = buildContactRecord('First', 'Client', VALID_EMAIL, VALID_PASSWORD);
        Contact secondContact = buildContactRecord('Second', 'Client', VALID_EMAIL, VALID_PASSWORD);
        Contact thirdContact = buildContactRecord('Third', 'Client', VALID_EMAIL, VALID_PASSWORD);
        insertContacts(new List<Contact>{firstContact, secondContact, thirdContact});

        // Determine the baseline selection using the actual REST service.
        MobileLoginService.LoginResponse baseline = callLogin(buildRequest(VALID_EMAIL, VALID_PASSWORD));
        System.assertEquals(true, baseline.success, 'Baseline login must succeed before creating Projects.');

        Map<Id, Contact> candidates = new Map<Id, Contact>{
            firstContact.Id => firstContact,
            secondContact.Id => secondContact,
            thirdContact.Id => thirdContact
        };
        Id initialId = (Id) baseline.contactId;
        System.assert(candidates.containsKey(initialId), 'Baseline Contact must belong to the test data.');
        Contact expectedContact = initialId == firstContact.Id ? secondContact : firstContact;

        List<Project__c> projects = new List<Project__c>{
            buildProjectRecord('Initial Client Project', initialId),
            buildProjectRecord('Expected Client Project One', expectedContact.Id),
            buildProjectRecord('Expected Client Project Two', expectedContact.Id),
            buildProjectRecord('Expected Client Project Three', expectedContact.Id)
        };
        insert as system projects;
        assertProjectCount(initialId, 1);
        assertProjectCount(expectedContact.Id, 3);
        Test.startTest();
        MobileLoginService.LoginResponse responseValue = callLogin(buildRequest(VALID_EMAIL, VALID_PASSWORD));
        Test.stopTest();
        assertSuccessfulLogin(responseValue, expectedContact.Id, expectedContact.FirstName + ' ' + expectedContact.LastName);
    }

    /**
     * @description Verifies successful authentication when multiple
     * matching Contacts have no associated Projects.
     */
    @IsTest
    static void testLoginDuplicateContactsWithoutProjects() {

        Contact firstContact = buildContactRecord('First', 'Client', VALID_EMAIL, VALID_PASSWORD);
        Contact secondContact = buildContactRecord('Second', 'Client', VALID_EMAIL, VALID_PASSWORD);
        insertContacts(new List<Contact>{firstContact, secondContact});
        Map<String, String> expectedContacts = new Map<String, String>{
                String.valueOf(firstContact.Id) => 'First Client',
                String.valueOf(secondContact.Id) => 'Second Client'
            };

        Test.startTest();
        MobileLoginService.LoginResponse responseValue = callLogin(buildRequest(VALID_EMAIL, VALID_PASSWORD));
        Test.stopTest();
        System.assertEquals(true, responseValue.success, 'A matching Contact must authenticate without Projects.');
        System.assertEquals(SUCCESS_MESSAGE, responseValue.message, 'Unexpected successful login message.');
        System.assert(expectedContacts.containsKey(responseValue.contactId), 'Selected Contact must belong to the test data.');
        System.assertEquals(expectedContacts.get(responseValue.contactId), responseValue.name, 'Returned name must match the selected Contact.');
    }

    /**
     * @description Verifies that a Contact with a higher project count cannot authenticate using an incorrect password case.
     */
    @IsTest
    static void testLoginPasswordTakesPriorityOverProjectCount() {

        Contact validContact = buildContactRecord('Valid', 'Client', VALID_EMAIL, VALID_PASSWORD);
        Contact invalidContact = buildContactRecord('Invalid', 'Client', VALID_EMAIL, LOWERCASE_PASSWORD);
        insertContacts(new List<Contact>{validContact, invalidContact});
        List<Project__c> projects = new List<Project__c>{
            buildProjectRecord('Invalid Client Project One', invalidContact.Id),
            buildProjectRecord('Invalid Client Project Two', invalidContact.Id)
        };

        insert as system projects;
        assertProjectCount(invalidContact.Id, 2);
        Test.startTest();
        MobileLoginService.LoginResponse responseValue = callLogin(buildRequest(VALID_EMAIL, VALID_PASSWORD));
        Test.stopTest();
        assertSuccessfulLogin(responseValue, validContact.Id, 'Valid Client');
    }

    /**
     * @description Verifies authentication safeguard when more than 500 matching Contacts exist in the database.
     */
    @IsTest
    static void testLoginExceedsMatchingContactLimit() {

        List<Contact> contacts = new List<Contact>();
        Integer expectedCount = MAX_MATCHING_CONTACTS + 1;
        for (Integer index = 0; index < expectedCount; index++) {

            contacts.add(buildContactRecord('Limit', 'Client ' + String.valueOf(index), VALID_EMAIL, VALID_PASSWORD));
        }

        // Bulk insert prevents DML operations inside the loop.
        insertContacts(contacts);
        Set<Id> testContactIds = new Set<Id>();
        for (Contact contactRecord : contacts) {
            testContactIds.add(contactRecord.Id);
        }

        // Verify the records actually exist with matching credentials.
        Integer matchingContactCount = [SELECT COUNT() FROM Contact WHERE Id IN :testContactIds AND Email = :VALID_EMAIL AND Password__c = :VALID_PASSWORD WITH SYSTEM_MODE];
        System.assertEquals(expectedCount, matchingContactCount, 'Exactly 501 matching test Contacts must exist.');
        Test.startTest();
        MobileLoginService.LoginResponse responseValue = callLogin(buildRequest(VALID_EMAIL, VALID_PASSWORD));
        Test.stopTest();
        assertFailedLogin(responseValue, SUPPORT_MESSAGE);
    }

    /**
     * @description Verifies initialization of LoginResponse fields.
     */
    @IsTest
    static void testLoginResponseConstructor() {

        Contact contactRecord = createContactRecord('Test', 'Name', VALID_EMAIL, VALID_PASSWORD);
        String contactId = String.valueOf(contactRecord.Id);
        Test.startTest();
        MobileLoginService.LoginResponse responseValue = new MobileLoginService.LoginResponse(true, 'Test Message', contactId, 'Test Name');
        Test.stopTest();
        System.assertEquals(true, responseValue.success, 'Constructor must initialize the success field.');
        System.assertEquals('Test Message', responseValue.message, 'Constructor must initialize the message field.');
        System.assertEquals(contactId, responseValue.contactId, 'Constructor must initialize the Contact Id field.');
        System.assertEquals('Test Name', responseValue.name, 'Constructor must initialize the name field.');
    }

    /**
     * @description Verifies login when a single matching Contact has multiple associated Projects.
     */
    @IsTest
    static void testLoginSingleContactWithProjects() {

        Contact contactRecord = createContactRecord('Project', 'Client', VALID_EMAIL, VALID_PASSWORD);
        List<Project__c> projects = new List<Project__c>{
            buildProjectRecord('Test Project One', contactRecord.Id),
            buildProjectRecord('Test Project Two', contactRecord.Id),
            buildProjectRecord('Test Project Three', contactRecord.Id)
        };

        insert as system projects;
        assertProjectCount(contactRecord.Id, 3);
        Test.startTest();
        MobileLoginService.LoginResponse responseValue = callLogin(buildRequest(VALID_EMAIL, VALID_PASSWORD));
        Test.stopTest();
        assertSuccessfulLogin(responseValue, contactRecord.Id, 'Project Client');
    }

    /**
     * @description Verifies that a Contact associated with Projects is selected over a Contact without Projects.
     */
    @IsTest
    static void testLoginProjectCountOverridesZeroCount() {

        Contact withoutProjects = buildContactRecord('Without', 'Projects', VALID_EMAIL, VALID_PASSWORD);
        Contact withProjects = buildContactRecord('With', 'Projects', VALID_EMAIL, VALID_PASSWORD);
        insertContacts(new List<Contact>{
            withoutProjects,
            withProjects
        });

        Project__c projectRecord = buildProjectRecord('Mobile Login Project', withProjects.Id);
        insert as system projectRecord;
        assertProjectCount(withoutProjects.Id, 0);
        assertProjectCount(withProjects.Id, 1);
        Test.startTest();
        MobileLoginService.LoginResponse responseValue = callLogin(buildRequest(VALID_EMAIL, VALID_PASSWORD));
        Test.stopTest();
        assertSuccessfulLogin(responseValue, withProjects.Id, 'With Projects');
    }
}