/**
 * -----------------------------------------------------------------------------
 * Class Name      : RegistrationLeadRestTest
 * Author          : Arelia
 * Created Date    : Oct 7, 2026
 * Last Modified By: Arelia
 * Last Modified On: Oct 7, 2026
 * Description     : Test class for RegistrationLeadRest.
 * -----------------------------------------------------------------------------
 */
@IsTest
private with sharing class RegistrationLeadRestTest {


    private static final String REGISTERED_ERROR = 'EMAIL_ALREADY_REGISTERED';
    private static final String INVALID_EMAIL_MESSAGE = 'Please enter a valid email address.';
    private static final String EMAIL_PARAMETER = 'email';
    private static final String SOURCE_PARAMETER = 'sourceLeadId';
    private static final String CACHE_HEADER = 'Cache-Control';
    private static final String NO_STORE = 'no-store';


    private static final String ENDPOINT =
        '/services/apexrest/registration/leads';

    private static final String VALID_FIRST_NAME =
        'Portal';

    private static final String VALID_LAST_NAME =
        'Customer';

    private static final String VALID_EMAIL =
        'portal.customer@example.com';

    private static final String VALID_PHONE =
        '+919876543210';

    private static final String VALID_LOCAL_PHONE =
        '9876543210';

    private static final String VALID_PASSWORD =
        'Password1!';

    private static final String DEFAULT_COMPANY =
        'Arelia Test';

    /*
     * =========================================================
     * REQUEST HELPERS
     * =========================================================
     */

    private static final String FIRST_NAME_PARAMETER = 'firstName';
    private static final String LAST_NAME_PARAMETER = 'lastName';
    private static final String PHONE_PARAMETER = 'phone';
    private static final String COMPANY_PARAMETER = 'companyName';
    private static final String PASSWORD_PARAMETER = 'password';
    private static final String CONFIRM_PARAMETER = 'confirmPassword';
    private static final String VALIDATION_FAILURE_MESSAGE = 'Expected validation failure.';
    private static final String FIRST_NAME_REQUIRED = 'First Name is required.';
    private static final String BODY_REQUIRED = 'Request body is required.';
    private static final String INVALID_SOURCE_ID = 'Invalid source Lead ID.';
    private static final String LONG_PASSWORD = 'Password1234567890!!!';
    private static final String SIGNUP_EMAIL = 'signup.success@example.com';
    private static final String DELETED_SOURCE_EMAIL = 'deleted.source@example.com';
    private static final String NO_CREDENTIALS_EMAIL = 'without.credentials@example.com';

    private static void prepareRequest(
        String requestBody
    ) {
        RestRequest requestValue =
            new RestRequest();

        requestValue.requestUri =
            ENDPOINT;

        requestValue.httpMethod =
            'POST';

        if (requestBody != null) {
            requestValue.requestBody =
                Blob.valueOf(requestBody);
        }

        RestContext.request =
            requestValue;

        RestContext.response =
            new RestResponse();
    }


    private static RegistrationLeadRest.LeadResponse invokeEndpoint(
        Map<String, Object> payload
    ) {
        prepareRequest(
            JSON.serialize(payload)
        );

        return RegistrationLeadRest.registerLead();
    }


    private static Map<String, Object> createValidPayload() {
        return new Map<String, Object>{
            FIRST_NAME_PARAMETER => VALID_FIRST_NAME,
            LAST_NAME_PARAMETER => VALID_LAST_NAME,
            EMAIL_PARAMETER => VALID_EMAIL,
            PHONE_PARAMETER => VALID_PHONE,
            COMPANY_PARAMETER => DEFAULT_COMPANY,
            PASSWORD_PARAMETER => VALID_PASSWORD,
            CONFIRM_PARAMETER => VALID_PASSWORD
        };
    }


    private static Map<String, Object> createConsultationPayload(
        String emailValue
    ) {
        return new Map<String, Object>{
            FIRST_NAME_PARAMETER => VALID_FIRST_NAME,
            LAST_NAME_PARAMETER => VALID_LAST_NAME,
            EMAIL_PARAMETER => emailValue,
            PHONE_PARAMETER => VALID_PHONE,
            COMPANY_PARAMETER => DEFAULT_COMPANY
        };
    }


    private static Lead createSourceLead(
        String emailValue,
        String passwordValue,
        String confirmPasswordValue
    ) {
        Lead leadRecord =
            new Lead(
                FirstName = 'Existing',
                LastName = 'Customer',
                Company = DEFAULT_COMPANY,
                Email = emailValue,
                Phone = VALID_LOCAL_PHONE,
                Enter_Password__c = passwordValue,
                Confirm_password__c = confirmPasswordValue
            );

        insert as system leadRecord;

        return leadRecord;
    }


    private static String createLongValue(Integer lengthValue) {
        return 'A'.repeat(lengthValue);
    }

    private static void assertBadRequest(
        RegistrationLeadRest.LeadResponse response,
        String expectedMessage
    ) {
        System.assertEquals(
            400,
            RestContext.response.statusCode,
            'HTTP status should be 400.'
        );

        System.assertEquals(
            false,
            response.success,
            'Response should indicate failure.'
        );

        System.assertEquals(
            null,
            response.leadId,
            'Lead Id should not be returned.'
        );

        System.assertEquals(
            expectedMessage,
            response.message,
            'Unexpected validation message.'
        );
    }


    /*
     * =========================================================
     * REQUEST BODY TESTS
     * =========================================================
     */

    @IsTest
    static void nullRequestReturns400() {
        RestContext.request =
            null;

        RestContext.response =
            new RestResponse();

        Test.startTest();
        RegistrationLeadRest.LeadResponse response =
            RegistrationLeadRest.registerLead();
        Test.stopTest();

        System.assertEquals(false, response.success, VALIDATION_FAILURE_MESSAGE);

        assertBadRequest(
            response,
            BODY_REQUIRED
        );
    }


    @IsTest
    static void nullRequestBodyReturns400() {
        prepareRequest(null);

        Test.startTest();
        RegistrationLeadRest.LeadResponse response =
            RegistrationLeadRest.registerLead();
        Test.stopTest();

        System.assertEquals(false, response.success, VALIDATION_FAILURE_MESSAGE);

        assertBadRequest(
            response,
            BODY_REQUIRED
        );
    }


    @IsTest
    static void blankRequestBodyReturns400() {
        prepareRequest('   ');

        Test.startTest();
        RegistrationLeadRest.LeadResponse response =
            RegistrationLeadRest.registerLead();
        Test.stopTest();

        System.assertEquals(false, response.success, VALIDATION_FAILURE_MESSAGE);

        assertBadRequest(
            response,
            BODY_REQUIRED
        );
    }


    @IsTest
    static void malformedJsonReturns400() {
        prepareRequest(
            '{"firstName":"Portal",'
        );

        Test.startTest();
        RegistrationLeadRest.LeadResponse response =
            RegistrationLeadRest.registerLead();
        Test.stopTest();

        System.assertEquals(false, response.success, VALIDATION_FAILURE_MESSAGE);

        assertBadRequest(
            response,
            'Invalid request format.'
        );
    }


    @IsTest
    static void nonMapJsonReturns500() {
        prepareRequest(
            '["Portal","Customer"]'
        );

        Test.startTest();
        RegistrationLeadRest.LeadResponse response =
            RegistrationLeadRest.registerLead();
        Test.stopTest();

        System.assertEquals(
            500,
            RestContext.response.statusCode,
            'Invalid JSON structure should reach the generic error handler.'
        );

        System.assertEquals(
            false,
            response.success,
            'Request should fail.'
        );

        System.assertEquals(
            null,
            response.leadId,
            'No Lead should be created.'
        );

        System.assertNotEquals(
            null,
            response.message,
            'An exception message should be returned.'
        );
    }


    /*
     * =========================================================
     * REQUIRED FIELD TESTS
     * =========================================================
     */

    @IsTest
    static void missingFirstNameReturns400() {
        Map<String, Object> payload =
            createValidPayload();

        payload.remove(
            FIRST_NAME_PARAMETER
        );

        Test.startTest();
        RegistrationLeadRest.LeadResponse response =
            invokeEndpoint(payload);
        Test.stopTest();

        System.assertEquals(false, response.success, VALIDATION_FAILURE_MESSAGE);

        assertBadRequest(
            response,
            FIRST_NAME_REQUIRED
        );
    }


    @IsTest
    static void nullFirstNameReturns400() {
        Map<String, Object> payload =
            createValidPayload();

        payload.put(
            FIRST_NAME_PARAMETER,
            null
        );

        Test.startTest();
        RegistrationLeadRest.LeadResponse response =
            invokeEndpoint(payload);
        Test.stopTest();

        System.assertEquals(false, response.success, VALIDATION_FAILURE_MESSAGE);

        assertBadRequest(
            response,
            FIRST_NAME_REQUIRED
        );
    }


    @IsTest
    static void nullStringFirstNameReturns400() {
        Map<String, Object> payload =
            createValidPayload();

        payload.put(
            FIRST_NAME_PARAMETER,
            'null'
        );

        Test.startTest();
        RegistrationLeadRest.LeadResponse response =
            invokeEndpoint(payload);
        Test.stopTest();

        System.assertEquals(false, response.success, VALIDATION_FAILURE_MESSAGE);

        assertBadRequest(
            response,
            FIRST_NAME_REQUIRED
        );
    }


    @IsTest
    static void missingLastNameReturns400() {
        Map<String, Object> payload =
            createValidPayload();

        payload.put(
            LAST_NAME_PARAMETER,
            ' '
        );

        Test.startTest();
        RegistrationLeadRest.LeadResponse response =
            invokeEndpoint(payload);
        Test.stopTest();

        System.assertEquals(false, response.success, VALIDATION_FAILURE_MESSAGE);

        assertBadRequest(
            response,
            'Last Name is required.'
        );
    }


    @IsTest
    static void missingEmailReturns400() {
        Map<String, Object> payload =
            createValidPayload();

        payload.remove(
            EMAIL_PARAMETER
        );

        Test.startTest();
        RegistrationLeadRest.LeadResponse response =
            invokeEndpoint(payload);
        Test.stopTest();

        System.assertEquals(false, response.success, VALIDATION_FAILURE_MESSAGE);

        assertBadRequest(
            response,
            'Email is required.'
        );
    }


    @IsTest
    static void missingPhoneReturns400() {
        Map<String, Object> payload =
            createValidPayload();

        payload.put(
            PHONE_PARAMETER,
            ''
        );

        Test.startTest();
        RegistrationLeadRest.LeadResponse response =
            invokeEndpoint(payload);
        Test.stopTest();

        System.assertEquals(false, response.success, VALIDATION_FAILURE_MESSAGE);

        assertBadRequest(
            response,
            'Phone number is required.'
        );
    }


    /*
     * =========================================================
     * EMAIL VALIDATION TESTS
     * =========================================================
     */

    @IsTest
    static void invalidEmailFormatsReturn400() {
        List<String> invalidEmails =
            new List<String>{
                'portal customer@example.com',
                'portal@@example.com',
                '@example.com',
                'portal@',
                'portal@examplecom',
                'portal@.com',
                'portal@example.c',
                '.portal@example.com',
                'portal.@example.com',
                'portal@.example.com'
            };

        Test.startTest();
        for (String emailValue : invalidEmails) {
            Map<String, Object> payload =
                createValidPayload();

            payload.put(
                EMAIL_PARAMETER,
                emailValue
            );

            RegistrationLeadRest.LeadResponse response =
                invokeEndpoint(payload);

            System.assertEquals(false, response.success, VALIDATION_FAILURE_MESSAGE);

            assertBadRequest(
                response,
                INVALID_EMAIL_MESSAGE
            );
        }
        Test.stopTest();
    }


    /*
     * =========================================================
     * PHONE VALIDATION TESTS
     * =========================================================
     */

    @IsTest
    static void invalidPhoneFormatsReturn400() {
        List<String> invalidPhones =
            new List<String>{
                '12345',
                '12345678901',
                '+123456',
                '+0123456789',
                '+1234567890123456',
                '98765ABCDE',
                '+91987654A210'
            };

        Test.startTest();
        for (String phoneValue : invalidPhones) {
            Map<String, Object> payload =
                createValidPayload();

            payload.put(
                PHONE_PARAMETER,
                phoneValue
            );

            RegistrationLeadRest.LeadResponse response =
                invokeEndpoint(payload);

            System.assertEquals(false, response.success, VALIDATION_FAILURE_MESSAGE);

            assertBadRequest(
                response,
                'Enter a valid phone number with country code '
                + '(for example, +919876543210).'
            );
        }
        Test.stopTest();
    }


    /*
     * =========================================================
     * PASSWORD VALIDATION TESTS
     * =========================================================
     */

    @IsTest
    static void missingPasswordReturns400() {
        Map<String, Object> payload =
            createValidPayload();

        payload.put(
            PASSWORD_PARAMETER,
            ''
        );

        Test.startTest();
        RegistrationLeadRest.LeadResponse response =
            invokeEndpoint(payload);
        Test.stopTest();

        System.assertEquals(false, response.success, VALIDATION_FAILURE_MESSAGE);

        assertBadRequest(
            response,
            'Enter Password is required.'
        );
    }


    @IsTest
    static void missingConfirmPasswordReturns400() {
        Map<String, Object> payload =
            createValidPayload();

        payload.put(
            CONFIRM_PARAMETER,
            ''
        );

        Test.startTest();
        RegistrationLeadRest.LeadResponse response =
            invokeEndpoint(payload);
        Test.stopTest();

        System.assertEquals(false, response.success, VALIDATION_FAILURE_MESSAGE);

        assertBadRequest(
            response,
            'Confirm Password is required.'
        );
    }


    @IsTest
    static void shortPasswordReturns400() {
        Map<String, Object> payload =
            createValidPayload();

        payload.put(
            PASSWORD_PARAMETER,
            'Aa1!abc'
        );

        payload.put(
            CONFIRM_PARAMETER,
            'Aa1!abc'
        );

        Test.startTest();
        RegistrationLeadRest.LeadResponse response =
            invokeEndpoint(payload);
        Test.stopTest();

        System.assertEquals(false, response.success, VALIDATION_FAILURE_MESSAGE);

        assertBadRequest(
            response,
            'Password must contain at least 8 characters.'
        );
    }


    @IsTest
    static void longPasswordReturns400() {
        String longPassword =
            LONG_PASSWORD;

        Map<String, Object> payload =
            createValidPayload();

        payload.put(
            PASSWORD_PARAMETER,
            longPassword
        );

        payload.put(
            CONFIRM_PARAMETER,
            longPassword
        );

        Test.startTest();
        RegistrationLeadRest.LeadResponse response =
            invokeEndpoint(payload);
        Test.stopTest();

        System.assertEquals(false, response.success, VALIDATION_FAILURE_MESSAGE);

        assertBadRequest(
            response,
            'Password cannot contain more than 20 characters.'
        );
    }


    @IsTest
    static void longConfirmPasswordReturns400() {
        Map<String, Object> payload =
            createValidPayload();

        payload.put(
            PASSWORD_PARAMETER,
            VALID_PASSWORD
        );

        payload.put(
            CONFIRM_PARAMETER,
            LONG_PASSWORD
        );

        Test.startTest();
        RegistrationLeadRest.LeadResponse response =
            invokeEndpoint(payload);
        Test.stopTest();

        System.assertEquals(false, response.success, VALIDATION_FAILURE_MESSAGE);

        assertBadRequest(
            response,
            'Confirm Password cannot contain more than 20 characters.'
        );
    }


    @IsTest
    static void mismatchedPasswordsReturn400() {
        Map<String, Object> payload =
            createValidPayload();

        payload.put(
            CONFIRM_PARAMETER,
            'Different1!'
        );

        Test.startTest();
        RegistrationLeadRest.LeadResponse response =
            invokeEndpoint(payload);
        Test.stopTest();

        System.assertEquals(false, response.success, VALIDATION_FAILURE_MESSAGE);

        assertBadRequest(
            response,
            'Password and Confirm Password do not match.'
        );
    }


    @IsTest
    static void passwordWithoutUppercaseReturns400() {
        Map<String, Object> payload =
            createValidPayload();

        payload.put(
            PASSWORD_PARAMETER,
            'password1!'
        );

        payload.put(
            CONFIRM_PARAMETER,
            'password1!'
        );

        Test.startTest();
        RegistrationLeadRest.LeadResponse response =
            invokeEndpoint(payload);
        Test.stopTest();

        System.assertEquals(false, response.success, VALIDATION_FAILURE_MESSAGE);

        assertBadRequest(
            response,
            'Password must contain at least one uppercase letter.'
        );
    }


    @IsTest
    static void passwordWithoutLowercaseReturns400() {
        Map<String, Object> payload =
            createValidPayload();

        payload.put(
            PASSWORD_PARAMETER,
            'PASSWORD1!'
        );

        payload.put(
            CONFIRM_PARAMETER,
            'PASSWORD1!'
        );

        Test.startTest();
        RegistrationLeadRest.LeadResponse response =
            invokeEndpoint(payload);
        Test.stopTest();

        System.assertEquals(false, response.success, VALIDATION_FAILURE_MESSAGE);

        assertBadRequest(
            response,
            'Password must contain at least one lowercase letter.'
        );
    }


    @IsTest
    static void passwordWithoutNumberReturns400() {
        Map<String, Object> payload =
            createValidPayload();

        payload.put(
            PASSWORD_PARAMETER,
            'Password!'
        );

        payload.put(
            CONFIRM_PARAMETER,
            'Password!'
        );

        Test.startTest();
        RegistrationLeadRest.LeadResponse response =
            invokeEndpoint(payload);
        Test.stopTest();

        System.assertEquals(false, response.success, VALIDATION_FAILURE_MESSAGE);

        assertBadRequest(
            response,
            'Password must contain at least one number.'
        );
    }


    @IsTest
    static void passwordWithoutSpecialCharacterReturns400() {
        Map<String, Object> payload =
            createValidPayload();

        payload.put(
            PASSWORD_PARAMETER,
            'Password1'
        );

        payload.put(
            CONFIRM_PARAMETER,
            'Password1'
        );

        Test.startTest();
        RegistrationLeadRest.LeadResponse response =
            invokeEndpoint(payload);
        Test.stopTest();

        System.assertEquals(false, response.success, VALIDATION_FAILURE_MESSAGE);

        assertBadRequest(
            response,
            'Password must contain at least one special character.'
        );
    }


    /*
     * =========================================================
     * SOURCE LEAD VALIDATION TESTS
     * =========================================================
     */

    @IsTest
    static void invalidSourceLeadIdReturns400() {
        Map<String, Object> payload =
            createConsultationPayload(
                VALID_EMAIL
            );

        payload.put(
            SOURCE_PARAMETER,
            'INVALID-ID'
        );

        Test.startTest();
        RegistrationLeadRest.LeadResponse response =
            invokeEndpoint(payload);
        Test.stopTest();

        System.assertEquals(false, response.success, VALIDATION_FAILURE_MESSAGE);

        assertBadRequest(
            response,
            INVALID_SOURCE_ID
        );
    }


    @IsTest
    static void nonLeadSourceIdReturns400() {
        Map<String, Object> payload =
            createConsultationPayload(
                VALID_EMAIL
            );

        payload.put(
            SOURCE_PARAMETER,
            UserInfo.getUserId()
        );

        Test.startTest();
        RegistrationLeadRest.LeadResponse response =
            invokeEndpoint(payload);
        Test.stopTest();

        System.assertEquals(false, response.success, VALIDATION_FAILURE_MESSAGE);

        assertBadRequest(
            response,
            INVALID_SOURCE_ID
        );
    }


    @IsTest
    static void deletedSourceLeadReturns404() {
        Lead sourceLead =
            createSourceLead(
                DELETED_SOURCE_EMAIL,
                VALID_PASSWORD,
                VALID_PASSWORD
            );

        Id sourceLeadId =
            sourceLead.Id;

        delete as system sourceLead;

        Map<String, Object> payload =
            createConsultationPayload(
                DELETED_SOURCE_EMAIL
            );

        payload.put(
            SOURCE_PARAMETER,
            sourceLeadId
        );

        Test.startTest();
        RegistrationLeadRest.LeadResponse response =
            invokeEndpoint(payload);
        Test.stopTest();

        System.assertEquals(
            404,
            RestContext.response.statusCode,
            'Missing source Lead should return 404.'
        );

        System.assertEquals(
            false,
            response.success,
            'Response should indicate failure.'
        );

        System.assertEquals(
            'The source customer account was not found.',
            response.message,
            'Unexpected response message.'
        );
    }


    @IsTest
    static void sourceLeadEmailMismatchReturns400() {
        Lead sourceLead =
            createSourceLead(
                'source.customer@example.com',
                VALID_PASSWORD,
                VALID_PASSWORD
            );

        Map<String, Object> payload =
            createConsultationPayload(
                'different.customer@example.com'
            );

        payload.put(
            SOURCE_PARAMETER,
            sourceLead.Id
        );

        Test.startTest();
        RegistrationLeadRest.LeadResponse response =
            invokeEndpoint(payload);
        Test.stopTest();

        System.assertEquals(false, response.success, VALIDATION_FAILURE_MESSAGE);

        assertBadRequest(
            response,
            'The source customer does not match the supplied email.'
        );
    }


    @IsTest
    static void sourceLeadWithoutCredentialsReturns400() {
        Lead sourceLead =
            createSourceLead(
                NO_CREDENTIALS_EMAIL,
                null,
                null
            );

        Map<String, Object> payload =
            createConsultationPayload(
                NO_CREDENTIALS_EMAIL
            );

        payload.put(
            SOURCE_PARAMETER,
            sourceLead.Id
        );

        Test.startTest();
        RegistrationLeadRest.LeadResponse response =
            invokeEndpoint(payload);
        Test.stopTest();

        System.assertEquals(false, response.success, VALIDATION_FAILURE_MESSAGE);

        assertBadRequest(
            response,
            'The source customer does not have portal credentials.'
        );
    }


    /*
     * =========================================================
     * SUCCESS TESTS
     * =========================================================
     */

    @IsTest
    static void prospectSignupReturns200() {
        Map<String, Object> payload =
            createValidPayload();

        payload.put(
            EMAIL_PARAMETER,
            SIGNUP_EMAIL
        );

        Test.startTest();

        RegistrationLeadRest.LeadResponse response =
            invokeEndpoint(payload);

        Test.stopTest();

        System.assertEquals(
            200,
            RestContext.response.statusCode,
            'Successful registration should return 200.'
        );

        System.assertEquals(
            true,
            response.success,
            'Registration should succeed.'
        );

        System.assertNotEquals(
            null,
            response.leadId,
            'Created Lead Id should be returned.'
        );

        System.assertEquals(
            'Prospect account created successfully.',
            response.message,
            'Unexpected success message.'
        );

        Lead createdLead = [
            SELECT
                FirstName,
                LastName,
                Email,
                Phone,
                Company,
                Enter_Password__c,
                Confirm_password__c
            FROM Lead
            WHERE Id = :response.leadId
            WITH SYSTEM_MODE
        ];

        System.assertEquals(
            VALID_FIRST_NAME,
            createdLead.FirstName,
            'First Name was not stored correctly.'
        );

        System.assertEquals(
            VALID_LAST_NAME,
            createdLead.LastName,
            'Last Name was not stored correctly.'
        );

        System.assertEquals(
            SIGNUP_EMAIL,
            createdLead.Email,
            'Email was not stored correctly.'
        );

        System.assertEquals(
            VALID_PHONE,
            createdLead.Phone,
            'Phone was not stored correctly.'
        );

        System.assertEquals(
            VALID_PASSWORD,
            createdLead.Enter_Password__c,
            'Password was not stored correctly.'
        );

        System.assertEquals(
            VALID_PASSWORD,
            createdLead.Confirm_password__c,
            'Confirm Password was not stored correctly.'
        );
    }


    @IsTest
    static void consultationWithoutPasswordReturns200() {
        Map<String, Object> payload =
            createConsultationPayload(
                'consultation@example.com'
            );

        payload.put(
            PHONE_PARAMETER,
            VALID_LOCAL_PHONE
        );

        payload.remove(
            COMPANY_PARAMETER
        );

        Test.startTest();

        RegistrationLeadRest.LeadResponse response =
            invokeEndpoint(payload);

        Test.stopTest();

        System.assertEquals(
            200,
            RestContext.response.statusCode,
            'Consultation registration should return 200.'
        );

        System.assertEquals(
            true,
            response.success,
            'Consultation registration should succeed.'
        );

        System.assertNotEquals(
            null,
            response.leadId,
            'A Lead should have been created.'
        );

        System.assertEquals(
            'Lead registered successfully.',
            response.message,
            'Unexpected consultation success message.'
        );

        Lead createdLead = [
            SELECT
                Company,
                Enter_Password__c,
                Confirm_password__c
            FROM Lead
            WHERE Id = :response.leadId
            WITH SYSTEM_MODE
        ];

        System.assertEquals(
            'self',
            createdLead.Company,
            'Company should default to self.'
        );

        System.assertEquals(
            null,
            createdLead.Enter_Password__c,
            'Consultation should not require a password.'
        );
    }


    @IsTest
    static void sourceLeadCredentialsAreCopied() {
        String sourceEmail =
            'credential.copy@example.com';

        Lead sourceLead =
            createSourceLead(
                sourceEmail,
                VALID_PASSWORD,
                VALID_PASSWORD
            );

        Map<String, Object> payload =
            createConsultationPayload(
                sourceEmail
            );

        payload.put(
            SOURCE_PARAMETER,
            sourceLead.Id
        );

        Test.startTest();

        RegistrationLeadRest.LeadResponse response =
            invokeEndpoint(payload);

        Test.stopTest();

        System.assertEquals(
            200,
            RestContext.response.statusCode,
            'Source Lead registration should succeed.'
        );

        System.assertEquals(
            true,
            response.success,
            'New Lead should be created.'
        );

        Lead createdLead = [
            SELECT
                Enter_Password__c,
                Confirm_password__c
            FROM Lead
            WHERE Id = :response.leadId
            WITH SYSTEM_MODE
        ];

        System.assertEquals(
            VALID_PASSWORD,
            createdLead.Enter_Password__c,
            'Password should be copied from source Lead.'
        );

        System.assertEquals(
            VALID_PASSWORD,
            createdLead.Confirm_password__c,
            'Confirm Password should be copied from source Lead.'
        );
    }


    @IsTest
    static void emailAndInputValuesAreNormalized() {
        Map<String, Object> payload =
            createValidPayload();

        payload.put(
            FIRST_NAME_PARAMETER,
            '  Portal  '
        );

        payload.put(
            LAST_NAME_PARAMETER,
            '  Client  '
        );

        payload.put(
            EMAIL_PARAMETER,
            '  NORMALIZED.USER@EXAMPLE.COM  '
        );

        payload.put(
            PHONE_PARAMETER,
            '  +919876543210  '
        );

        payload.put(
            COMPANY_PARAMETER,
            '  Arelia Space  '
        );

        Test.startTest();
        RegistrationLeadRest.LeadResponse response =
            invokeEndpoint(payload);
        Test.stopTest();

        System.assertEquals(
            200,
            RestContext.response.statusCode,
            'Normalized input should be accepted.'
        );

        Lead createdLead = [
            SELECT
                FirstName,
                LastName,
                Email,
                Phone,
                Company
            FROM Lead
            WHERE Id = :response.leadId
            WITH SYSTEM_MODE
        ];

        System.assertEquals(
            VALID_FIRST_NAME,
            createdLead.FirstName,
            'First Name should be trimmed.'
        );

        System.assertEquals(
            'Client',
            createdLead.LastName,
            'Last Name should be trimmed.'
        );

        System.assertEquals(
            'normalized.user@example.com',
            createdLead.Email,
            'Email should be normalized.'
        );

        System.assertEquals(
            VALID_PHONE,
            createdLead.Phone,
            'Phone should be trimmed.'
        );

        System.assertEquals(
            'Arelia Space',
            createdLead.Company,
            'Company should be trimmed.'
        );
    }


    /*
     * =========================================================
     * DUPLICATE EMAIL TEST
     * =========================================================
     */

    @IsTest
    static void duplicateEmailCanCreateMultipleLeads() {
        String duplicateEmail =
            'duplicate.allowed@example.com';

        Map<String, Object> firstPayload =
            createConsultationPayload(
                duplicateEmail
            );

        Test.startTest();
        RegistrationLeadRest.LeadResponse firstResponse =
            invokeEndpoint(firstPayload);

        System.assertEquals(
            true,
            firstResponse.success,
            'First Lead should be created.'
        );

        Map<String, Object> secondPayload =
            createConsultationPayload(
                duplicateEmail
            );

        RegistrationLeadRest.LeadResponse secondResponse =
            invokeEndpoint(secondPayload);
        Test.stopTest();

        System.assertEquals(
            true,
            secondResponse.success,
            'Second Lead with same email should also be created.'
        );

        System.assertNotEquals(
            firstResponse.leadId,
            secondResponse.leadId,
            'Two separate Lead records should be created.'
        );

        List<Lead> duplicateLeads = [
            SELECT Id
            FROM Lead
            WHERE Email = :duplicateEmail
            WITH SYSTEM_MODE
        ];

        System.assertEquals(
            2,
            duplicateLeads.size(),
            'Two Leads should exist with the same email.'
        );
    }


    /*
     * =========================================================
     * DATABASE ERROR HANDLING
     * =========================================================
     */

    @IsTest
    static void leadInsertFailureReturns400() {
        Map<String, Object> payload =
            createConsultationPayload(
                'dml.failure@example.com'
            );

        payload.put(
            COMPANY_PARAMETER,
            createLongValue(300)
        );

        Test.startTest();
        RegistrationLeadRest.LeadResponse response =
            invokeEndpoint(payload);
        Test.stopTest();

        System.assertEquals(
            400,
            RestContext.response.statusCode,
            'Invalid Lead data should return 400.'
        );

        System.assertEquals(
            false,
            response.success,
            'Lead creation should fail.'
        );

        System.assertEquals(
            null,
            response.leadId,
            'Failed insertion should not return a Lead Id.'
        );

        System.assertNotEquals(
            null,
            response.message,
            'Salesforce DML error should be returned.'
        );
    }

    private static RegistrationLeadRest.LeadResponse checkEmail(String emailValue) {
        Map<String, Object> payload = new Map<String, Object>{EMAIL_PARAMETER => emailValue};
        prepareRequest(JSON.serialize(payload));
        RestContext.request.addParameter('checkEmail', 'true');
        return RegistrationLeadRest.registerLead();
    }

    private static void createClient(String emailValue, String passwordValue) {
        Contact client = new Contact(
            LastName = 'Portal Client', Email = emailValue, Password__c = passwordValue
        );
        insert as system client;
    }

    private static void assertAvailable(RegistrationLeadRest.LeadResponse response) {
        System.assertEquals(200, RestContext.response.statusCode, 'Email should be available.');
        System.assertEquals(true, response.success, 'Availability check should succeed.');
        System.assertEquals(null, response.leadId, 'Availability check must not create a Lead.');
        System.assertEquals(null, response.errorCode, 'No error code should be returned.');
        System.assertEquals(null, response.message, 'No error message should be returned.');
        assertNoCache();
    }

    private static void assertNoCache() {
        System.assertEquals(NO_STORE, RestContext.response.headers.get(CACHE_HEADER),
            'Email availability responses must not be cached.');
    }

    private static void assertRegistered(RegistrationLeadRest.LeadResponse response) {
        assertBadRequest(response, System.Label.Portal_Signup_Email_Already_Registered);
        System.assertEquals(REGISTERED_ERROR, response.errorCode, 'Incorrect duplicate error code.');
    }

    @IsTest
    static void availableEmailDoesNotCreateLead() {
        Test.startTest();
        RegistrationLeadRest.LeadResponse response = checkEmail(VALID_EMAIL);
        Test.stopTest();
        System.assertEquals(true, response.success, 'Unregistered email should be available.');
        assertAvailable(response);
        Integer leadCount = [SELECT COUNT() FROM Lead WHERE Email = :VALID_EMAIL WITH SYSTEM_MODE];
        System.assertEquals(0, leadCount, 'Email check must not insert a Lead.');
    }

    @IsTest
    static void checkMissingEmailReturns400() {
        Test.startTest();
        RegistrationLeadRest.LeadResponse response = checkEmail(null);
        Test.stopTest();
        System.assertEquals(false, response.success, 'Missing email must fail.');
        assertBadRequest(response, INVALID_EMAIL_MESSAGE);
        System.assertEquals(null, response.errorCode, 'Invalid email is not a duplicate.');
        assertNoCache();
    }

    @IsTest
    static void checkInvalidEmailReturns400() {
        Test.startTest();
        RegistrationLeadRest.LeadResponse response = checkEmail('invalid-email');
        Test.stopTest();
        System.assertEquals(false, response.success, 'Invalid email must fail.');
        assertBadRequest(response, INVALID_EMAIL_MESSAGE);
        assertNoCache();
    }

    @IsTest
    static void checkLongEmailReturns400() {
        String longEmail = createLongValue(70) + '@example.com';
        Test.startTest();
        RegistrationLeadRest.LeadResponse response = checkEmail(longEmail);
        Test.stopTest();
        System.assertEquals(false, response.success, 'Email longer than 80 characters must fail.');
        assertBadRequest(response, INVALID_EMAIL_MESSAGE);
        assertNoCache();
    }

    @IsTest
    static void checkRegisteredLeadReturns400() {
        createSourceLead(VALID_EMAIL, VALID_PASSWORD, VALID_PASSWORD);
        Test.startTest();
        RegistrationLeadRest.LeadResponse response = checkEmail('  ' + VALID_EMAIL.toUpperCase() + '  ');
        Test.stopTest();
        System.assertEquals(REGISTERED_ERROR, response.errorCode, 'Normalized email must match Lead.');
        assertRegistered(response);
        assertNoCache();
    }

    @IsTest
    static void checkRegisteredContactReturns400() {
        createClient(VALID_EMAIL, VALID_PASSWORD);
        Test.startTest();
        RegistrationLeadRest.LeadResponse response = checkEmail(VALID_EMAIL);
        Test.stopTest();
        System.assertEquals(REGISTERED_ERROR, response.errorCode, 'Registered Contact must be detected.');
        assertRegistered(response);
        assertNoCache();
    }

    @IsTest
    static void checkLeadWithoutPasswordReturns200() {
        createSourceLead(VALID_EMAIL, null, null);
        Test.startTest();
        RegistrationLeadRest.LeadResponse response = checkEmail(VALID_EMAIL);
        Test.stopTest();
        System.assertEquals(true, response.success, 'Consultation Lead must not block signup.');
        assertAvailable(response);
    }

    @IsTest
    static void checkContactWithoutPasswordReturns200() {
        createClient(VALID_EMAIL, null);
        Test.startTest();
        RegistrationLeadRest.LeadResponse response = checkEmail(VALID_EMAIL);
        Test.stopTest();
        System.assertEquals(true, response.success, 'Contact without credentials must not block signup.');
        assertAvailable(response);
    }

    @IsTest
    static void signupWithRegisteredLeadReturns400() {
        createSourceLead(VALID_EMAIL, VALID_PASSWORD, VALID_PASSWORD);
        Map<String, Object> payload = createValidPayload();
        Test.startTest();
        RegistrationLeadRest.LeadResponse response = invokeEndpoint(payload);
        Test.stopTest();
        System.assertEquals(REGISTERED_ERROR, response.errorCode, 'Duplicate Lead signup must fail.');
        assertRegistered(response);
        Integer leadCount = [SELECT COUNT() FROM Lead WHERE Email = :VALID_EMAIL WITH SYSTEM_MODE];
        System.assertEquals(1, leadCount, 'Duplicate signup must not insert another Lead.');
    }

    @IsTest
    static void signupWithRegisteredContactReturns400() {
        createClient(VALID_EMAIL, VALID_PASSWORD);
        Map<String, Object> payload = createValidPayload();
        Test.startTest();
        RegistrationLeadRest.LeadResponse response = invokeEndpoint(payload);
        Test.stopTest();
        System.assertEquals(REGISTERED_ERROR, response.errorCode, 'Duplicate Contact signup must fail.');
        assertRegistered(response);
        Integer leadCount = [SELECT COUNT() FROM Lead WHERE Email = :VALID_EMAIL WITH SYSTEM_MODE];
        System.assertEquals(0, leadCount, 'Duplicate Contact signup must not insert a Lead.');
    }

    @IsTest
    static void sourceWithoutConfirmPasswordCopiesPassword() {
        Lead source = createSourceLead(VALID_EMAIL, VALID_PASSWORD, null);
        Map<String, Object> payload = createConsultationPayload(VALID_EMAIL);
        payload.put(SOURCE_PARAMETER, source.Id);
        Test.startTest();
        RegistrationLeadRest.LeadResponse response = invokeEndpoint(payload);
        Test.stopTest();
        System.assertEquals(true, response.success, 'Source registration should succeed.');
        System.assertEquals(200, RestContext.response.statusCode, 'Expected successful registration.');
        System.assertNotEquals(source.Id, response.leadId, 'A separate Lead should be created.');
        Lead createdLead = [SELECT Enter_Password__c, Confirm_password__c FROM Lead
            WHERE Id = :response.leadId WITH SYSTEM_MODE];
        System.assertEquals(VALID_PASSWORD, createdLead.Enter_Password__c, 'Original password must be copied.');
        System.assertEquals(VALID_PASSWORD, createdLead.Confirm_password__c, 'Confirmation must use original password.');
    }
}