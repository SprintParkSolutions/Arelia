@RestResource(urlMapping='/mobileForgotPassword/*')
global without sharing class MobileForgotPasswordService {
    private static final String SENT = 'If your email identifies a portal account, a verification code has been sent. If no code arrives, contact support.';
    private static final String INVALID = 'That code is invalid or has expired. Request a new code if needed.';
    private static final Integer MAX_ATTEMPTS = 5;
    private static final Integer MAX_RECORDS = 500;

    global class ResponseDTO {
        public Boolean success;
        public String message;
        public String requestId;
    }

    public virtual class VerificationMailer {
        public virtual void send(String email, String otp) {
            RegistrationFormController.sendVerificationEmail(email, otp);
        }
    }
    @TestVisible private static VerificationMailer mailer = new VerificationMailer();

    private class AccountScope {
        Map<Id, Lead> leads = new Map<Id, Lead>();
        Map<Id, Contact> contacts = new Map<Id, Contact>();
        String accountKey;
        String fingerprint;
    }
    private class ResetException extends Exception {}

    @HttpPost
    global static ResponseDTO handleRequest() {
        RestContext.response.addHeader('Cache-Control', 'no-store');
        Map<String, Object> input;
        try {
            input = (Map<String, Object>) JSON.deserializeUntyped(RestContext.request.requestBody.toString());
            if (input == null) return result(false, 'Invalid request body.');
        } catch (Exception e) {
            return result(false, 'Invalid request body.');
        }
        String path = RestContext.request.requestURI;
        if (!path.endsWith('/sendOtp') && !path.endsWith('/verifyOtp') && !path.endsWith('/reset')) {
            return result(false, 'Unknown action.');
        }
        // Catching an exception does not automatically roll back earlier DML.
        Savepoint checkpoint = Database.setSavepoint();
        try {
            String email = value(input, 'email').trim().toLowerCase();
            if (String.isBlank(email) || email.length() > 80 ||
                !Pattern.matches('^[^\\s@]+@[^\\s@]+\\.[^\\s@]+$', email)) {
                return result(false, 'Please enter a valid email address.');
            }
            if (path.endsWith('/sendOtp')) return sendOtp(email);
            return checkOrReset(input, email, path.endsWith('/reset'));
        } catch (Exception e) {
            Database.rollback(checkpoint);
            return result(false, 'Unable to complete the password reset. Please try again or contact support.');
        } finally {
            Database.releaseSavepoint(checkpoint);
        }
    }

    private static ResponseDTO sendOtp(String email) {
        String token = EncodingUtil.convertToHex(Crypto.generateAesKey(256));
        ResponseDTO response = result(true, SENT);
        response.requestId = token;
        AccountScope scope = resolve(email);
        // Unknown and ambiguous emails get the same response shape, without an email or stored request.
        if (scope == null) return response;
        List<Portal_Password_Reset__c> existing = [
            SELECT Id, Sent_At__c FROM Portal_Password_Reset__c
            WHERE Account_Key__c = :scope.accountKey LIMIT 1 FOR UPDATE
        ];
        Portal_Password_Reset__c state = existing.isEmpty()
            ? new Portal_Password_Reset__c(Account_Key__c = scope.accountKey) : existing[0];
        if (state.Sent_At__c != null && state.Sent_At__c.addSeconds(60) > Datetime.now()) {
            // Do not disclose whether an account exists, or replace its active code during cooldown.
            return response;
        }
        Integer randomValue = Crypto.getRandomInteger();
        Integer code = 100000 + Math.abs(Math.mod(randomValue, 900000));
        String otp = String.valueOf(code);
        state.Email__c = email;
        state.Request_Hash__c = digest(token);
        state.OTP_Hash__c = digest(token + ':' + otp);
        state.Scope_Hash__c = scope.fingerprint;
        state.Expires_At__c = Datetime.now().addMinutes(10);
        state.Sent_At__c = Datetime.now();
        state.Attempts__c = 0;
        upsert state;
        mailer.send(email, otp);
        return response;
    }

    private static ResponseDTO checkOrReset(Map<String, Object> input, String email, Boolean reset) {
        String token = value(input, 'requestId');
        String otp = value(input, 'otp').trim();
        if (!Pattern.matches('^[a-f0-9]{64}$', token)) return result(false, INVALID);
        String tokenHash = digest(token);
        List<Portal_Password_Reset__c> requests = [
            SELECT Id, Account_Key__c, Email__c, OTP_Hash__c, Scope_Hash__c, Expires_At__c, Attempts__c
            FROM Portal_Password_Reset__c WHERE Request_Hash__c = :tokenHash LIMIT 1 FOR UPDATE
        ];
        if (requests.isEmpty()) return result(false, INVALID);
        Portal_Password_Reset__c state = requests[0];
        if (state.Email__c != email || state.Expires_At__c == null ||
            state.Expires_At__c <= Datetime.now() || String.isBlank(state.OTP_Hash__c) ||
            state.Attempts__c >= MAX_ATTEMPTS) return result(false, INVALID);
        if (!Pattern.matches('^[0-9]{6}$', otp) ||
            !state.OTP_Hash__c.equals(digest(token + ':' + otp))) {
            state.Attempts__c = state.Attempts__c == null ? 1 : state.Attempts__c + 1;
            update state;
            return result(false, INVALID);
        }
        AccountScope scope = resolve(email);
        if (scope == null || scope.accountKey != state.Account_Key__c || scope.fingerprint != state.Scope_Hash__c) {
            return result(false, 'Your account changed. Please request a new verification code.');
        }
        if (!reset) return result(true, 'OTP verified successfully.');

        String password = value(input, 'newPassword');
        Integer maxLength = Contact.Password__c.getDescribe().getLength();
        maxLength = Math.min(maxLength, Lead.Enter_Password__c.getDescribe().getLength());
        maxLength = Math.min(maxLength, Lead.Confirm_password__c.getDescribe().getLength());
        if (String.isBlank(password) || password.length() < 8 || password.length() > maxLength) {
            return result(false, 'Password must contain between 8 and ' + maxLength + ' characters.');
        }
        // The existing login trims passwords; reject invisible leading/trailing characters rather than save an unusable password.
        if (!password.equals(password.trim())) return result(false, 'Password must not start or end with spaces.');

        Set<Id> leadIds = scope.leads.keySet();
        Set<Id> contactIds = scope.contacts.keySet();
        List<Lead> lockedLeads = [SELECT Id, IsConverted FROM Lead WHERE Id IN :leadIds FOR UPDATE];
        List<Contact> lockedContacts = [SELECT Id FROM Contact WHERE Id IN :contactIds FOR UPDATE];
        scope = resolve(email);
        if (scope == null || scope.fingerprint != state.Scope_Hash__c) {
            return result(false, 'Your account changed. Please request a new verification code.');
        }
        List<Lead> changes = new List<Lead>();
        for (Lead record : lockedLeads) {
            if (!record.IsConverted) changes.add(new Lead(Id = record.Id,
                Enter_Password__c = password, Confirm_password__c = password));
        }
        for (Contact record : lockedContacts) record.Password__c = password;
        if (!changes.isEmpty()) update changes;
        if (!lockedContacts.isEmpty()) update lockedContacts;
        // Consume only after every credential has been updated. handleRequest rolls back all changes on failure.
        state.OTP_Hash__c = null;
        state.Expires_At__c = null;
        update state;
        return result(true, 'Your password has been updated. You can now log in.');
    }

    // Email locates candidates only. Membership comes exclusively from explicit project/conversion links.
    private static AccountScope resolve(String email) {
        List<Lead> candidates = [
            SELECT Id, Portal_Account_Key__c FROM Lead WHERE IsConverted = false AND Email = :email LIMIT 501
        ];
        List<Contact> contactCandidates = [SELECT Id FROM Contact WHERE Email = :email LIMIT 501];
        if (candidates.size() > MAX_RECORDS || contactCandidates.size() > MAX_RECORDS) return null;
        if (candidates.isEmpty() && contactCandidates.isEmpty()) return null;
        Set<Id> candidateContactIds = new Map<Id, Contact>(contactCandidates).keySet();
        Set<Id> roots = new Set<Id>();
        for (Lead candidate : candidates) roots.add(rootId(candidate));
        List<Lead> convertedMatches = [
            SELECT Id, Portal_Account_Key__c
            FROM Lead WHERE IsConverted = true AND ConvertedContactId IN :candidateContactIds LIMIT 501
        ];
        if (convertedMatches.size() > MAX_RECORDS) return null;
        for (Lead candidate : convertedMatches) roots.add(rootId(candidate));
        if (roots.size() > 1) return null;

        AccountScope scope = new AccountScope();
        if (roots.isEmpty()) {
            if (contactCandidates.size() != 1) return null;
            Contact contact = contactCandidates[0];
            scope.accountKey = String.valueOf(contact.Id);
            scope.contacts = new Map<Id, Contact>([
                SELECT Id, Email, Password__c FROM Contact WHERE Id = :contact.Id
            ]);
        } else {
            Id accountLeadId = new List<Id>(roots)[0];
            scope.accountKey = String.valueOf(accountLeadId);
            scope.leads = new Map<Id, Lead>([
                SELECT Id, Email, Enter_Password__c, IsConverted, ConvertedContactId, Portal_Account_Key__c
                FROM Lead WHERE Id = :accountLeadId OR Portal_Account_Key__c = :scope.accountKey LIMIT 501
            ]);
            Lead owner = scope.leads.get(accountLeadId);
            if (owner == null || rootId(owner) != owner.Id || scope.leads.size() > MAX_RECORDS) return null;

            Set<Id> contactIds = new Set<Id>();
            for (Lead member : scope.leads.values()) {
                if (member.IsConverted && member.ConvertedContactId != null) contactIds.add(member.ConvertedContactId);
            }
            if (!contactIds.containsAll(candidateContactIds)) return null;
            scope.contacts = new Map<Id, Contact>([
                SELECT Id, Email, Password__c FROM Contact WHERE Id IN :contactIds
            ]);

            // A Contact shared by separate portal account keys is an ambiguous credential.
            List<Lead> linkedConversions = [
                SELECT Id, Portal_Account_Key__c
                FROM Lead WHERE IsConverted = true AND ConvertedContactId IN :contactIds LIMIT 501
            ];
            if (linkedConversions.size() > MAX_RECORDS) return null;
            for (Lead linked : linkedConversions) if (rootId(linked) != accountLeadId) return null;

            Boolean ownsMailbox = !owner.IsConverted && sameEmail(owner.Email, email);
            for (Contact contact : scope.contacts.values()) {
                if (sameEmail(contact.Email, email)) ownsMailbox = true;
            }
            if (!ownsMailbox) return null;
        }

        List<String> snapshot = new List<String>();
        for (Lead member : scope.leads.values()) {
            snapshot.add(JSON.serialize(new List<String>{ String.valueOf(member.Id), member.Portal_Account_Key__c,
                String.valueOf(member.IsConverted), String.valueOf(member.ConvertedContactId), member.Email,
                member.IsConverted ? null : member.Enter_Password__c }));
        }
        for (Contact contact : scope.contacts.values()) {
            snapshot.add(JSON.serialize(new List<String>{ String.valueOf(contact.Id), contact.Email, contact.Password__c }));
        }
        snapshot.sort();
        scope.fingerprint = digest(JSON.serialize(snapshot));
        return scope;
    }

    private static Id rootId(Lead record) {
        if (String.isBlank(record.Portal_Account_Key__c)) return record.Id;
        Id root = Id.valueOf(record.Portal_Account_Key__c);
        if (root.getSObjectType() != Lead.SObjectType) throw new ResetException('Invalid portal account link.');
        return root;
    }
    private static Boolean sameEmail(String left, String right) {
        return left != null && left.trim().equalsIgnoreCase(right);
    }
    private static String value(Map<String, Object> input, String key) {
        return input.get(key) == null ? '' : String.valueOf(input.get(key));
    }
    private static String digest(String input) {
        return EncodingUtil.convertToHex(Crypto.generateDigest('SHA-256', Blob.valueOf(input)));
    }
    private static ResponseDTO result(Boolean success, String message) {
        ResponseDTO response = new ResponseDTO();
        response.success = success;
        response.message = message;
        return response;
    }
}