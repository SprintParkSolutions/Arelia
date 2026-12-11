/**
 * @description Test class for MobileForgotPasswordService.
 * Covers OTP generation, verification, password reset,
 * converted and unconverted Leads, Contact authentication,
 * portal account membership, expiry, cooldown, attempt limits,
 * delivery failure and request validation.
 */
@IsTest(SeeAllData=false)
private class MobileForgotPasswordServiceTest {

    private static final String OLD_PASSWORD = 'Example123!';
    private static final String NEW_PASSWORD = 'Updated456!';
    private static final String CASE_ONLY_PASSWORD = 'eXample123!';
    private static final String RESET_ENDPOINT = '/services/apexrest/mobileForgotPassword/';
    private static final String PROSPECT_LOGIN_ENDPOINT = '/services/apexrest/registration/lead/login';
    private static final String CLIENT_LOGIN_ENDPOINT = '/services/apexrest/mobileLogin';
    private static final String HTTP_POST = 'POST';
    private static final String ACTION_SEND_OTP = 'sendOtp';
    private static final String ACTION_VERIFY_OTP = 'verifyOtp';
    private static final String ACTION_RESET = 'reset';
    private static final String EMAIL_KEY = 'email';
    private static final String PASSWORD_KEY = 'password';
    private static final String NEW_PASSWORD_KEY = 'newPassword';
    private static final String REQUEST_ID_KEY = 'requestId';
    private static final String OTP_KEY = 'otp';
    private static final String TEST_PHONE = '9876543210';
    private static final String FIXTURE_PREFIX = 'Reset fixture ';
    private static final String CLIENT_LAST_NAME = 'Client';
    private static final String DEFAULT_OTP = '123456';
    private static final String ALTERNATIVE_OTP = '654321';
    private static final String OTP_PATTERN = '^[0-9]{6}$';
    private static final Integer REQUEST_ID_LENGTH = 64;
    private static final Integer MAX_ATTEMPTS = 5;
    private static final Integer COOLDOWN_SECONDS = 61;

    /**
     * @description Simulates a verification email delivery failure.
     */
    private class MailFailureException extends Exception {
    }

    /**
     * @description Captures verification email information
     * without sending an actual email.
     */
    private class CaptureMailer
        extends MobileForgotPasswordService.VerificationMailer {

        public String otp;
        public String email;
        public Integer count = 0;
        public Boolean fail = false;

        /**
         * @description Captures the recipient and verification code.
         * @param target Recipient email address.
         * @param code Generated verification code.
         */
        public override void send(String target, String code) {

            if (fail) {
                throw new MailFailureException('Delivery failed');
            }

            email = target;
            otp = code;
            count++;
        }
    }

    /**
     * @description Installs the test verification mailer.
     * @return Configured CaptureMailer instance.
     */
    private static CaptureMailer useMailer() {

        CaptureMailer sender = new CaptureMailer();

        MobileForgotPasswordService.mailer = sender;

        return sender;
    }

    /**
     * @description Inserts an isolated test record using
     * operation-level duplicate rule options.
     * @param recordValue Test record to insert.
     */
    private static void insertFixture(SObject recordValue) {

        Database.DMLOptions options =
            new Database.DMLOptions();

        options.DuplicateRuleHeader.allowSave = true;
        options.optAllOrNone = true;

        Database.SaveResult result = Database.insert(
            recordValue,
            options,
            AccessLevel.SYSTEM_MODE
        );

        System.assertEquals(
            true,
            result.isSuccess(),
            'Test fixture must be inserted successfully.'
        );
    }

    /**
     * @description Creates an isolated Lead test record.
     * @param emailAddress Lead email address.
     * @param rootId Original portal account Lead Id.
     * @return Inserted Lead record.
     */
    private static Lead createLead(
        String emailAddress,
        Id rootId
    ) {

        Lead leadRecord = new Lead(
            FirstName = 'Reset',
            LastName = CLIENT_LAST_NAME,
            Company = 'self',
            Email = emailAddress,
            Phone = TEST_PHONE,
            Enter_Password__c = OLD_PASSWORD,
            Confirm_password__c = OLD_PASSWORD,
            Portal_Account_Key__c = rootId == null
                ? null
                : String.valueOf(rootId)
        );

        insertFixture(leadRecord);

        return leadRecord;
    }

    /**
     * @description Retrieves a valid converted Lead status.
     * @return Converted Lead status label.
     */
    private static String getConvertedLeadStatus() {

        List<LeadStatus> statuses = [
            SELECT MasterLabel
            FROM LeadStatus
            WHERE IsConverted = true
            WITH SYSTEM_MODE
            ORDER BY SortOrder
            LIMIT 1
        ];

        System.assertEquals(
            false,
            statuses.isEmpty(),
            'A converted Lead status must be configured.'
        );

        return statuses[0].MasterLabel;
    }

    /**
     * @description Creates a dedicated Account and Contact
     * for Lead conversion.
     * @param leadRecord Lead being converted.
     * @return Inserted conversion target Contact.
     */
    private static Contact createConversionContact(
        Lead leadRecord
    ) {

        Account targetAccount = new Account(
            Name = FIXTURE_PREFIX + leadRecord.Id
        );

        insert as system targetAccount;

        Contact targetContact = new Contact(
            AccountId = targetAccount.Id,
            LastName = FIXTURE_PREFIX + leadRecord.Id,
            Email = leadRecord.Email
        );

        insertFixture(targetContact);

        return targetContact;
    }

    /**
     * @description Retrieves a Contact created by the current test.
     * @param contactId Contact Id.
     * @return Matching Contact record.
     */
    private static Contact getContact(Id contactId) {

        return [
            SELECT Id, Email, AccountId
            FROM Contact
            WHERE Id = :contactId
            WITH SYSTEM_MODE
            LIMIT 1
        ];
    }

    /**
     * @description Converts a test Lead using an existing
     * test Contact or a newly created conversion Contact.
     * @param leadRecord Lead to convert.
     * @param existingContactId Optional test Contact Id.
     * @return Converted Contact record.
     */
    private static Contact convertLead(
        Lead leadRecord,
        Id existingContactId
    ) {

        Lead conversionReadyLead = new Lead(
            Id = leadRecord.Id,
            Project_Request_Submitted__c = true,
            Site_Visit_Manager_Approval__c = true,
            Approval_Status__c = 'Approved'
        );

        update as system conversionReadyLead;

        Contact targetContact = existingContactId == null
            ? createConversionContact(leadRecord)
            : getContact(existingContactId);

        Database.LeadConvert conversion =
            new Database.LeadConvert();

        conversion.setLeadId(leadRecord.Id);
        conversion.setOwnerId(UserInfo.getUserId());
        conversion.setConvertedStatus(getConvertedLeadStatus());

        conversion.setOpportunityName(
            'Password reset regression ' + leadRecord.Id
        );

        conversion.setAccountId(targetContact.AccountId);
        conversion.setContactId(targetContact.Id);

        Database.LeadConvertResult converted =
            Database.convertLead(conversion);

        System.assertEquals(
            true,
            converted.isSuccess(),
            'Test Lead conversion must succeed.'
        );

        Contact client = getContact(
            converted.getContactId()
        );

        Contact credentialUpdate = new Contact(
            Id = client.Id,
            Password__c = OLD_PASSWORD
        );

        update as system credentialUpdate;

        return client;
    }

    /**
     * @description Initializes the REST request and response.
     * @param endpoint REST endpoint.
     * @param input Request payload.
     */
    private static void prepareRequest(
        String endpoint,
        Map<String, Object> input
    ) {

        RestRequest requestValue = new RestRequest();

        requestValue.requestURI = endpoint;
        requestValue.httpMethod = HTTP_POST;

        requestValue.requestBody = Blob.valueOf(
            JSON.serialize(input)
        );

        RestContext.request = requestValue;
        RestContext.response = new RestResponse();
    }

    /**
     * @description Executes a password reset REST action.
     * @param action Requested password reset action.
     * @param input Request payload.
     * @return Password reset response.
     */
    private static MobileForgotPasswordService.ResponseDTO call(
        String action,
        Map<String, Object> input
    ) {

        prepareRequest(
            RESET_ENDPOINT + action,
            input
        );

        return MobileForgotPasswordService.handleRequest();
    }

    /**
     * @description Requests a verification code.
     * @param emailAddress Recipient email.
     * @return Password reset response.
     */
    private static MobileForgotPasswordService.ResponseDTO sendOtp(
        String emailAddress
    ) {

        return call(
            ACTION_SEND_OTP,
            new Map<String, Object>{
                EMAIL_KEY => emailAddress
            }
        );
    }

    /**
     * @description Builds a password reset request payload.
     * @param emailAddress Account email address.
     * @param requestId Password reset request token.
     * @param otp Verification code.
     * @return Request payload.
     */
    private static Map<String, Object> buildPayload(
        String emailAddress,
        String requestId,
        String otp
    ) {

        return new Map<String, Object>{
            EMAIL_KEY => emailAddress,
            REQUEST_ID_KEY => requestId,
            OTP_KEY => otp,
            NEW_PASSWORD_KEY => NEW_PASSWORD
        };
    }

    /**
     * @description Executes prospect authentication.
     * @param emailAddress Account email address.
     * @param passwordValue Account password.
     * @return Whether authentication succeeded.
     */
    private static Boolean prospectLogin(
        String emailAddress,
        String passwordValue
    ) {

        prepareRequest(
            PROSPECT_LOGIN_ENDPOINT,
            new Map<String, Object>{
                EMAIL_KEY => emailAddress,
                PASSWORD_KEY => passwordValue
            }
        );

        return ProspectLeadLoginRestController.loginProspect().success;
    }

    /**
     * @description Executes client authentication.
     * @param emailAddress Account email address.
     * @param passwordValue Account password.
     * @return Whether authentication succeeded.
     */
    private static Boolean clientLogin(
        String emailAddress,
        String passwordValue
    ) {

        prepareRequest(
            CLIENT_LOGIN_ENDPOINT,
            new Map<String, Object>{
                'username' => emailAddress,
                PASSWORD_KEY => passwordValue
            }
        );

        return MobileLoginService.login().success;
    }

    /**
     * @description Verifies the password stored on a Contact.
     * @param contactId Test Contact Id.
     * @param expectedPassword Expected password.
     */
    private static void assertContactPassword(
        Id contactId,
        String expectedPassword
    ) {

        Contact contactRecord = [
            SELECT Password__c
            FROM Contact
            WHERE Id = :contactId
            WITH SYSTEM_MODE
            LIMIT 1
        ];

        System.assertEquals(
            expectedPassword,
            contactRecord.Password__c,
            'Contact password must match the expected value.'
        );
    }

    /**
     * @description Verifies passwords stored on multiple Contacts.
     * @param contactIds Test Contact Ids.
     * @param expectedPassword Expected password.
     */
    private static void assertContactPasswords(
        Set<Id> contactIds,
        String expectedPassword
    ) {

        List<Contact> contacts = [
            SELECT Id, Password__c
            FROM Contact
            WHERE Id IN :contactIds
            WITH SYSTEM_MODE
        ];

        System.assertEquals(
            contactIds.size(),
            contacts.size(),
            'All expected test Contacts must exist.'
        );

        for (Contact contactRecord : contacts) {

            System.assertEquals(
                expectedPassword,
                contactRecord.Password__c,
                'Every Contact password must match the expected value.'
            );
        }
    }

    /**
     * @description Verifies the password stored on a Lead.
     * @param leadId Test Lead Id.
     * @param expectedPassword Expected password.
     */
    private static void assertLeadPassword(
        Id leadId,
        String expectedPassword
    ) {

        Lead leadRecord = [
            SELECT Enter_Password__c
            FROM Lead
            WHERE Id = :leadId
            WITH SYSTEM_MODE
            LIMIT 1
        ];

        System.assertEquals(
            expectedPassword,
            leadRecord.Enter_Password__c,
            'Lead password must match the expected value.'
        );
    }

    /**
     * @description Verifies password and confirmation fields
     * for all supplied test Leads.
     * @param leadIds Test Lead Ids.
     * @param expectedPassword Expected password.
     */
    private static void assertLeadPasswords(
        Set<Id> leadIds,
        String expectedPassword
    ) {

        List<Lead> leads = [
            SELECT Id, Enter_Password__c, Confirm_password__c
            FROM Lead
            WHERE Id IN :leadIds
            WITH SYSTEM_MODE
        ];

        System.assertEquals(
            leadIds.size(),
            leads.size(),
            'All expected test Leads must exist.'
        );

        for (Lead leadRecord : leads) {

            System.assertEquals(
                expectedPassword,
                leadRecord.Enter_Password__c,
                'Lead password must be updated.'
            );

            System.assertEquals(
                expectedPassword,
                leadRecord.Confirm_password__c,
                'Lead confirmation password must be updated.'
            );
        }
    }

    /**
     * @description Retrieves the reset state for an account.
     * @param accountId Test account identity.
     * @return Password reset state.
     */
    private static Portal_Password_Reset__c getResetState(
        Id accountId
    ) {

        String accountKey = String.valueOf(accountId);

        return [
            SELECT Id, Attempts__c, Expires_At__c, Sent_At__c
            FROM Portal_Password_Reset__c
            WHERE Account_Key__c = :accountKey
            WITH SYSTEM_MODE
            LIMIT 1
        ];
    }

    /**
     * @description Verifies the number of reset records
     * within the isolated test transaction.
     * @param expectedCount Expected number of reset records.
     */
    private static void assertResetRecordCount(
        Integer expectedCount
    ) {

        Integer actualCount = [
            SELECT COUNT()
            FROM Portal_Password_Reset__c
            WITH SYSTEM_MODE
        ];

        System.assertEquals(
            expectedCount,
            actualCount,
            'Unexpected number of password reset records.'
        );
    }

    /**
     * @description Verifies the captured verification email count.
     * @param sender Test verification mailer.
     * @param expectedCount Expected email count.
     */
    private static void assertMailCount(
        CaptureMailer sender,
        Integer expectedCount
    ) {

        System.assertEquals(
            expectedCount,
            sender.count,
            'Unexpected number of verification emails.'
        );
    }

    /**
     * @description Verifies successful OTP delivery and token creation.
     * @param responseValue Password reset response.
     */
    private static void assertOtpSent(
        MobileForgotPasswordService.ResponseDTO responseValue
    ) {

        System.assertEquals(
            true,
            responseValue.success,
            'OTP request must succeed.'
        );

        System.assertNotEquals(
            null,
            responseValue.requestId,
            'OTP request must return a request token.'
        );

        System.assertEquals(
            REQUEST_ID_LENGTH,
            responseValue.requestId.length(),
            'Request token must contain 64 characters.'
        );
    }

    /**
     * @description Verifies successful prospect authentication
     * with the replacement password and rejection of the old password.
     * @param emailAddress Account email.
     * @param replacementPassword Replacement password.
     */
    private static void assertProspectPasswordChanged(
        String emailAddress,
        String replacementPassword
    ) {

        System.assertEquals(
            true,
            prospectLogin(emailAddress, replacementPassword),
            'Prospect login must accept the replacement password.'
        );

        System.assertEquals(
            false,
            prospectLogin(emailAddress, OLD_PASSWORD),
            'Prospect login must reject the old password.'
        );
    }

    /**
     * @description Verifies password reset for a single
     * unconverted Lead.
     */
    @IsTest
    static void singleUnconvertedProjectCanReset() {

        Lead original = createLead(
            'single-lead-reset@example.com',
            null
        );

        CaptureMailer sender = useMailer();

        Test.startTest();

        MobileForgotPasswordService.ResponseDTO sent =
            sendOtp(original.Email);

        assertOtpSent(sent);
        assertMailCount(sender, 1);

        Map<String, Object> input = buildPayload(
            original.Email,
            sent.requestId,
            sender.otp
        );

        System.assertEquals(
            true,
            call(ACTION_VERIFY_OTP, input).success,
            'The generated OTP must verify successfully.'
        );

        System.assertEquals(
            true,
            call(ACTION_RESET, input).success,
            'The unconverted Lead password must reset.'
        );

        assertProspectPasswordChanged(
            original.Email,
            NEW_PASSWORD
        );

        Test.stopTest();
    }

    /**
     * @description Verifies that an unconverted account
     * and its additional projects reset together.
     */
    @IsTest
    static void unconvertedAccountAndProjectsResetTogether() {

        Lead original = createLead(
            'lead-reset@example.com',
            null
        );

        Lead additional = createLead(
            original.Email,
            original.Id
        );

        CaptureMailer sender = useMailer();

        Test.startTest();

        MobileForgotPasswordService.ResponseDTO sent =
            sendOtp(' LEAD-RESET@example.com ');

        assertOtpSent(sent);
        assertMailCount(sender, 1);

        System.assertEquals(
            original.Email,
            sender.email,
            'Recipient email must be normalized.'
        );

        System.assertEquals(
            true,
            Pattern.matches(OTP_PATTERN, sender.otp),
            'Verification code must contain six digits.'
        );

        Map<String, Object> input = buildPayload(
            original.Email,
            sent.requestId,
            sender.otp
        );

        System.assertEquals(
            true,
            call(ACTION_VERIFY_OTP, input).success,
            'The generated OTP must verify.'
        );

        System.assertEquals(
            true,
            call(ACTION_RESET, input).success,
            'The linked account credentials must reset.'
        );

        System.assertEquals(
            false,
            call(ACTION_RESET, input).success,
            'A consumed code cannot be reused.'
        );

        assertLeadPasswords(
            new Set<Id>{ original.Id, additional.Id },
            NEW_PASSWORD
        );

        assertProspectPasswordChanged(
            original.Email,
            NEW_PASSWORD
        );

        Test.stopTest();
    }

    /**
     * @description Verifies that a converted account uses
     * the current Contact email for password reset.
     */
    @IsTest
    static void convertedAccountUsesCurrentContactEmail() {

        String updatedEmail = 'after-reset@example.com';

        Lead original = createLead(
            'before-reset@example.com',
            null
        );

        Contact client = convertLead(original, null);

        Contact emailUpdate = new Contact(
            Id = client.Id,
            Email = updatedEmail
        );

        update as system emailUpdate;

        CaptureMailer sender = useMailer();

        Test.startTest();

        System.assertEquals(
            true,
            sendOtp(original.Email).success,
            'An outdated email must receive the generic response.'
        );

        System.assertEquals(
            0,
            sender.count,
            'Converted Lead email is not a reset alias.'
        );

        MobileForgotPasswordService.ResponseDTO sent =
            sendOtp(updatedEmail);

        assertOtpSent(sent);
        assertMailCount(sender, 1);

        System.assertEquals(
            true,
            call(
                ACTION_RESET,
                buildPayload(
                    updatedEmail,
                    sent.requestId,
                    sender.otp
                )
            ).success,
            'Password reset must use the current Contact email.'
        );

        assertContactPassword(client.Id, NEW_PASSWORD);

        assertProspectPasswordChanged(
            updatedEmail,
            NEW_PASSWORD
        );

        Test.stopTest();
    }

    /**
     * @description Verifies password reset across converted
     * and unconverted projects with multiple Contacts.
     */
    @IsTest
    static void mixedProjectsAndMultipleContactsResetTogether() {

        Lead original = createLead(
            'mixed-reset@example.com',
            null
        );

        Lead convertedProject = createLead(
            original.Email,
            original.Id
        );

        Lead openProject = createLead(
            original.Email,
            original.Id
        );

        Contact first = convertLead(original, null);

        Contact second = convertLead(
            convertedProject,
            null
        );

        CaptureMailer sender = useMailer();

        Test.startTest();

        MobileForgotPasswordService.ResponseDTO sent =
            sendOtp(original.Email);

        assertOtpSent(sent);
        assertMailCount(sender, 1);

        System.assertEquals(
            true,
            call(
                ACTION_RESET,
                buildPayload(
                    original.Email,
                    sent.requestId,
                    sender.otp
                )
            ).success,
            'All linked account credentials must reset.'
        );

        assertContactPasswords(
            new Set<Id>{ first.Id, second.Id },
            NEW_PASSWORD
        );

        assertLeadPassword(
            openProject.Id,
            NEW_PASSWORD
        );

        assertProspectPasswordChanged(
            original.Email,
            NEW_PASSWORD
        );

        Test.stopTest();
    }

    /**
     * @description Verifies password reset for one converted
     * project and one unconverted project.
     */
    @IsTest
    static void oneConvertedAndOneUnconvertedProjectResetTogether() {

        Lead original = createLead(
            'two-stage-reset@example.com',
            null
        );

        Lead openProject = createLead(
            original.Email,
            original.Id
        );

        Contact client = convertLead(original, null);

        CaptureMailer sender = useMailer();

        Test.startTest();

        MobileForgotPasswordService.ResponseDTO sent =
            sendOtp(original.Email);

        assertOtpSent(sent);
        assertMailCount(sender, 1);

        System.assertEquals(
            true,
            call(
                ACTION_RESET,
                buildPayload(
                    original.Email,
                    sent.requestId,
                    sender.otp
                )
            ).success,
            'Converted and unconverted credentials must reset together.'
        );

        assertContactPassword(
            client.Id,
            NEW_PASSWORD
        );

        assertLeadPassword(
            openProject.Id,
            NEW_PASSWORD
        );

        Test.stopTest();
    }

    /**
     * @description Verifies password reset for two converted
     * projects with separate Contacts.
     */
    @IsTest
    static void twoConvertedProjectsWithSeparateContactsResetTogether() {

        Lead original = createLead(
            'two-converted-reset@example.com',
            null
        );

        Lead additional = createLead(
            original.Email,
            original.Id
        );

        Contact first = convertLead(original, null);
        Contact second = convertLead(additional, null);

        CaptureMailer sender = useMailer();

        Test.startTest();

        MobileForgotPasswordService.ResponseDTO sent =
            sendOtp(original.Email);

        assertOtpSent(sent);
        assertMailCount(sender, 1);

        System.assertEquals(
            true,
            call(
                ACTION_RESET,
                buildPayload(
                    original.Email,
                    sent.requestId,
                    sender.otp
                )
            ).success,
            'Both converted project credentials must reset.'
        );

        assertContactPasswords(
            new Set<Id>{ first.Id, second.Id },
            NEW_PASSWORD
        );

        Test.stopTest();
    }

    /**
     * @description Verifies that projects sharing a Contact
     * belong to one credential scope.
     */
    @IsTest
    static void projectsSharingAContactAreOneCredentialScope() {

        Lead first = createLead(
            'shared-contact@example.com',
            null
        );

        Lead second = createLead(
            first.Email,
            first.Id
        );

        Contact client = convertLead(first, null);

        convertLead(second, client.Id);

        CaptureMailer sender = useMailer();

        Test.startTest();

        MobileForgotPasswordService.ResponseDTO sent =
            sendOtp(first.Email);

        assertOtpSent(sent);
        assertMailCount(sender, 1);

        System.assertEquals(
            true,
            call(
                ACTION_RESET,
                buildPayload(
                    first.Email,
                    sent.requestId,
                    sender.otp
                )
            ).success,
            'Shared Contact credentials must reset successfully.'
        );

        assertContactPassword(
            client.Id,
            NEW_PASSWORD
        );

        Test.stopTest();
    }

    /**
     * @description Verifies password reset for a standalone Contact.
     */
    @IsTest
    static void standaloneContactCanReset() {

        Contact client = new Contact(
            LastName = CLIENT_LAST_NAME,
            Email = 'contact-reset@example.com',
            Password__c = OLD_PASSWORD
        );

        insert as system client;

        CaptureMailer sender = useMailer();

        Test.startTest();

        MobileForgotPasswordService.ResponseDTO sent =
            sendOtp(client.Email);

        assertOtpSent(sent);

        System.assertEquals(
            true,
            call(
                ACTION_RESET,
                buildPayload(
                    client.Email,
                    sent.requestId,
                    sender.otp
                )
            ).success,
            'Standalone Contact password must reset.'
        );

        assertContactPassword(
            client.Id,
            NEW_PASSWORD
        );

        Test.stopTest();
    }

    /**
     * @description Verifies unrelated accounts are not
     * combined solely because their emails match.
     */
    @IsTest
    static void unrelatedAccountsAreNotCombinedByEmail() {

        String emailAddress = 'ambiguous-reset@example.com';

        createLead(emailAddress, null);
        createLead(emailAddress, null);

        CaptureMailer sender = useMailer();

        Test.startTest();

        MobileForgotPasswordService.ResponseDTO ambiguous =
            sendOtp(emailAddress);

        MobileForgotPasswordService.ResponseDTO missing =
            sendOtp('missing-reset@example.com');

        System.assertEquals(
            true,
            ambiguous.success,
            'Ambiguous accounts must receive the generic response.'
        );

        System.assertEquals(
            missing.message,
            ambiguous.message,
            'Missing and ambiguous accounts must be indistinguishable.'
        );

        System.assertEquals(
            REQUEST_ID_LENGTH,
            ambiguous.requestId.length(),
            'Generic response must include a request token.'
        );

        assertMailCount(sender, 0);
        assertResetRecordCount(0);

        System.assertEquals(
            false,
            call(
                ACTION_RESET,
                buildPayload(
                    emailAddress,
                    ambiguous.requestId,
                    DEFAULT_OTP
                )
            ).success,
            'An ambiguous account must not permit password reset.'
        );

        Test.stopTest();
    }

    /**
     * @description Verifies that an unrelated Contact
     * cannot join a Lead account through email alone.
     */
    @IsTest
    static void unrelatedContactDoesNotJoinLeadByEmail() {

        String emailAddress = 'unrelated-reset@example.com';

        createLead(emailAddress, null);

        Contact unrelatedContact = new Contact(
            LastName = 'Unrelated',
            Email = emailAddress,
            Password__c = OLD_PASSWORD
        );

        insert as system unrelatedContact;

        CaptureMailer sender = useMailer();

        Test.startTest();

        System.assertEquals(
            true,
            sendOtp(emailAddress).success,
            'Ambiguous credentials must receive a generic response.'
        );

        assertMailCount(sender, 0);
        assertResetRecordCount(0);

        Test.stopTest();
    }

    /**
     * @description Verifies account reset is locked
     * after five incorrect verification attempts.
     */
    @IsTest
    static void incorrectCodesLockAfterFiveAttempts() {

        Lead original = createLead(
            'attempts-reset@example.com',
            null
        );

        CaptureMailer sender = useMailer();

        Test.startTest();

        MobileForgotPasswordService.ResponseDTO sent =
            sendOtp(original.Email);

        String wrongOtp = sender.otp == DEFAULT_OTP
            ? ALTERNATIVE_OTP
            : DEFAULT_OTP;

        Map<String, Object> invalidInput = buildPayload(
            original.Email,
            sent.requestId,
            wrongOtp
        );

        for (
            Integer attempt = 0;
            attempt < MAX_ATTEMPTS;
            attempt++
        ) {

            System.assertEquals(
                false,
                call(ACTION_VERIFY_OTP, invalidInput).success,
                'Incorrect OTP must be rejected on attempt '
                    + String.valueOf(attempt + 1)
            );
        }

        System.assertEquals(
            false,
            call(
                ACTION_RESET,
                buildPayload(
                    original.Email,
                    sent.requestId,
                    sender.otp
                )
            ).success,
            'Correct OTP must be rejected after five failures.'
        );

        Portal_Password_Reset__c state =
            getResetState(original.Id);

        System.assertEquals(
            MAX_ATTEMPTS,
            state.Attempts__c,
            'Failed verification attempts must equal five.'
        );

        assertLeadPassword(
            original.Id,
            OLD_PASSWORD
        );

        Test.stopTest();
    }

    /**
     * @description Verifies expired codes cannot
     * be used for verification or password reset.
     */
    @IsTest
    static void expiredCodeCannotVerifyOrReset() {

        Lead original = createLead(
            'expired-reset@example.com',
            null
        );

        CaptureMailer sender = useMailer();

        Test.startTest();

        MobileForgotPasswordService.ResponseDTO sent =
            sendOtp(original.Email);

        Portal_Password_Reset__c state =
            getResetState(original.Id);

        state.Expires_At__c =
            Datetime.now().addSeconds(-1);

        update as system state;

        Map<String, Object> input = buildPayload(
            original.Email,
            sent.requestId,
            sender.otp
        );

        System.assertEquals(
            false,
            call(ACTION_VERIFY_OTP, input).success,
            'Expired OTP must not verify.'
        );

        System.assertEquals(
            false,
            call(ACTION_RESET, input).success,
            'Expired OTP must not reset the password.'
        );

        Test.stopTest();
    }

    /**
     * @description Verifies resend cooldown and replacement
     * of the previous verification request.
     */
    @IsTest
    static void resendReplacesRequestAndHonorsCooldown() {

        Lead original = createLead(
            'resend-reset@example.com',
            null
        );

        CaptureMailer sender = useMailer();

        Test.startTest();

        MobileForgotPasswordService.ResponseDTO first =
            sendOtp(original.Email);

        String oldCode = sender.otp;

        sendOtp(original.Email);

        assertMailCount(sender, 1);

        Portal_Password_Reset__c state =
            getResetState(original.Id);

        state.Sent_At__c =
            Datetime.now().addSeconds(-COOLDOWN_SECONDS);

        update as system state;

        MobileForgotPasswordService.ResponseDTO second =
            sendOtp(original.Email);

        assertMailCount(sender, 2);

        System.assertNotEquals(
            first.requestId,
            second.requestId,
            'Resend must generate a new request token.'
        );

        System.assertEquals(
            false,
            call(
                ACTION_RESET,
                buildPayload(
                    original.Email,
                    first.requestId,
                    oldCode
                )
            ).success,
            'Previous verification request must be invalidated.'
        );

        System.assertEquals(
            true,
            call(
                ACTION_RESET,
                buildPayload(
                    original.Email,
                    second.requestId,
                    sender.otp
                )
            ).success,
            'Replacement verification request must reset the password.'
        );

        Test.stopTest();
    }

    /**
     * @description Verifies that a reset request is bound
     * to its original email and credential scope.
     */
    @IsTest
    static void requestCannotBeUsedForAnotherEmailOrChangedAccount() {

        Lead original = createLead(
            'bound-reset@example.com',
            null
        );

        CaptureMailer sender = useMailer();

        Test.startTest();

        MobileForgotPasswordService.ResponseDTO sent =
            sendOtp(original.Email);

        System.assertEquals(
            false,
            call(
                ACTION_RESET,
                buildPayload(
                    'different@example.com',
                    sent.requestId,
                    sender.otp
                )
            ).success,
            'A reset request cannot be used for another email.'
        );

        createLead(
            original.Email,
            original.Id
        );

        System.assertEquals(
            false,
            call(
                ACTION_RESET,
                buildPayload(
                    original.Email,
                    sent.requestId,
                    sender.otp
                )
            ).success,
            'New project membership requires a fresh code.'
        );

        assertLeadPassword(
            original.Id,
            OLD_PASSWORD
        );

        Test.stopTest();
    }

    /**
     * @description Verifies invalid replacement passwords
     * do not consume a valid verification code.
     */
    @IsTest
    static void invalidPasswordDoesNotConsumeValidCode() {

        Lead original = createLead(
            'validation-reset@example.com',
            null
        );

        CaptureMailer sender = useMailer();

        Test.startTest();

        MobileForgotPasswordService.ResponseDTO sent =
            sendOtp(original.Email);

        Map<String, Object> input = buildPayload(
            original.Email,
            sent.requestId,
            sender.otp
        );

        input.put(
            NEW_PASSWORD_KEY,
            'short'
        );

        System.assertEquals(
            false,
            call(ACTION_RESET, input).success,
            'A password shorter than eight characters must be rejected.'
        );

        input.put(
            NEW_PASSWORD_KEY,
            ' ' + NEW_PASSWORD
        );

        System.assertEquals(
            false,
            call(ACTION_RESET, input).success,
            'A password with leading whitespace must be rejected.'
        );

        input.put(
            NEW_PASSWORD_KEY,
            NEW_PASSWORD
        );

        System.assertEquals(
            true,
            call(ACTION_RESET, input).success,
            'Valid OTP must remain usable after password validation failures.'
        );

        Test.stopTest();
    }

    /**
     * @description Verifies verification email delivery failure
     * rolls back the password reset state.
     */
    @IsTest
    static void deliveryFailureRollsBackResetState() {

        Lead original = createLead(
            'mail-failure@example.com',
            null
        );

        CaptureMailer sender = useMailer();

        sender.fail = true;

        Test.startTest();

        System.assertEquals(
            false,
            sendOtp(original.Email).success,
            'Verification email failure must return an unsuccessful response.'
        );

        assertResetRecordCount(0);

        Test.stopTest();
    }

    /**
     * @description Verifies malformed and unsupported requests
     * fail without permitting a password reset.
     */
    @IsTest
    static void malformedRequestsFailClosed() {

        Test.startTest();

        System.assertEquals(
            false,
            sendOtp('invalid-email').success,
            'Invalid email addresses must be rejected.'
        );

        System.assertEquals(
            false,
            call(
                'unknown',
                new Map<String, Object>()
            ).success,
            'Unsupported REST actions must be rejected.'
        );

        System.assertEquals(
            false,
            call(
                ACTION_RESET,
                buildPayload(
                    'valid@example.com',
                    '',
                    DEFAULT_OTP
                )
            ).success,
            'Missing request tokens must be rejected.'
        );

        RestContext.request.requestBody =
            Blob.valueOf('not-json');

        System.assertEquals(
            false,
            MobileForgotPasswordService.handleRequest().success,
            'Malformed JSON must be rejected.'
        );

        Test.stopTest();
    }

    /**
     * @description Verifies that a case-only password change
     * invalidates the previous password in both login services.
     */
    @IsTest
    static void caseOnlyResetInvalidatesOldPasswordOnBothLoginPaths() {

        Lead original = createLead(
            'case-reset@example.com',
            null
        );

        createLead(
            original.Email,
            original.Id
        );

        convertLead(original, null);

        CaptureMailer sender = useMailer();

        Test.startTest();

        MobileForgotPasswordService.ResponseDTO sent =
            sendOtp(original.Email);

        Map<String, Object> input = buildPayload(
            original.Email,
            sent.requestId,
            sender.otp
        );

        input.put(
            NEW_PASSWORD_KEY,
            CASE_ONLY_PASSWORD
        );

        System.assertEquals(
            true,
            call(ACTION_RESET, input).success,
            'A case-only password change must succeed.'
        );

        assertProspectPasswordChanged(
            original.Email,
            CASE_ONLY_PASSWORD
        );

        System.assertEquals(
            true,
            clientLogin(
                original.Email,
                CASE_ONLY_PASSWORD
            ),
            'Client login must accept the case-sensitive replacement password.'
        );

        System.assertEquals(
            false,
            clientLogin(
                original.Email,
                OLD_PASSWORD
            ),
            'Client login must reject the previous password case.'
        );

        Test.stopTest();
    }

    /**
     * @description Verifies Lead conversion invalidates
     * a previously issued password reset request.
     */
    @IsTest
    static void conversionDuringResetRequiresAnotherCode() {

        Lead original = createLead(
            'conversion-reset@example.com',
            null
        );

        CaptureMailer sender = useMailer();

        MobileForgotPasswordService.ResponseDTO sent =
            sendOtp(original.Email);

        convertLead(original, null);

        Test.startTest();

        System.assertEquals(
            false,
            call(
                ACTION_RESET,
                buildPayload(
                    original.Email,
                    sent.requestId,
                    sender.otp
                )
            ).success,
            'Lead conversion must invalidate the existing reset request.'
        );

        Test.stopTest();
    }
}