/**
 * @description Test class for CaseCreationEmailHandler
 * and CaseTrigger.
 * Covers Project-stage and Opportunity-stage case creation,
 * case closure, supervisor linking, email template selection,
 * missing configuration and exception handling.
 */
@IsTest
private class CaseCreationEmailHandlerTest {

    private static final String CLIENT_EMAIL = 'caseclient@test.example';
    private static final String CLIENT_LAST_NAME = 'Case Test Client';
    private static final String SUPERVISOR_ALIAS = 'supUser';
    private static final String PROJECT_NAME = 'Test Support Project';
    private static final String OPPORTUNITY_NAME = 'Test Support Opportunity';
    private static final String CASE_SUBJECT = 'Test Support Case';
    private static final String STATUS_NEW = 'New';
    private static final String STATUS_CLOSED = 'Closed';

    // =====================================================
    // TEST DATA SETUP
    // =====================================================

    /**
     * @description Creates the Supervisor User and email
     * templates required by the handler.
     */
    @TestSetup
    static void setupData() {

        User supervisor = TestDataUtility.createSupervisorUser(SUPERVISOR_ALIAS);
        Profile adminProfile = [SELECT Id FROM Profile WHERE Name = 'System Administrator' LIMIT 1];
        supervisor.ProfileId = adminProfile.Id;
        update supervisor;
        System.runAs(new User(Id = UserInfo.getUserId())) {
            createEmailTemplates();
        }
    }

    /**
     * @description Retrieves all email template developer names from the configured Custom Labels.
     * @return Set<String> Email template developer names.
     */
    private static Set<String> getTemplateNames() {

        return new Set<String>{
            System.Label.Arelia_Client_Case_Template,
            System.Label.Arelia_Opportunity_Client_Case_Template,
            System.Label.Arelia_Supervisor_Case_Template,
            System.Label.Arelia_Opportunity_Supervisor_Case_Template,
            System.Label.Arelia_Case_Closure_Client_Template,
            System.Label.Arelia_Opportunity_Case_Closure_Client_Template,
            System.Label.Arelia_Case_Closure_Supervisor_Template,
            System.Label.Arelia_Opportunity_Case_Closure_Supervisor_Template
        };
    }

    /**
     * @description Creates missing email templates using
     * the developer names configured in Custom Labels.
     */
    private static void createEmailTemplates() {

        Set<String> templateNames = getTemplateNames();

        Set<String> existingTemplateNames =
            new Set<String>();

        for (EmailTemplate template : [
            SELECT DeveloperName
            FROM EmailTemplate
            WHERE DeveloperName IN :templateNames
        ]) {
            existingTemplateNames.add(template.DeveloperName);
        }

        List<EmailTemplate> templatesToInsert = new List<EmailTemplate>();
        for (String templateName : templateNames) {
            if (String.isNotBlank(templateName) && !existingTemplateNames.contains(templateName)) {
                templatesToInsert.add(new EmailTemplate(
                        Name = templateName,
                        DeveloperName = templateName,
                        FolderId = UserInfo.getUserId(),
                        TemplateType = 'text',
                        Subject = 'Support Case Notification',
                        Body = 'Your support case has been updated.',
                        IsActive = true
                    )
                );
            }
        }

        if (!templatesToInsert.isEmpty()) {
            insert templatesToInsert;
        }
    }

    // =====================================================
    // TEST DATA HELPERS
    // =====================================================

    /**
     * @description Retrieves the test Supervisor User.
     * @return User Test Supervisor User.
     */
    private static User getSupervisor() {

        return [SELECT Id, Email, IsActive FROM User WHERE Alias = :SUPERVISOR_ALIAS AND IsActive = true LIMIT 1];
    }

    /**
     * @description Creates a test Client Contact.
     * @return Contact Created Client Contact.
     */
    private static Contact createClient() {

        return TestDataUtility.createContact(CLIENT_LAST_NAME, CLIENT_EMAIL, 'password123');
    }

    /**
     * @description Populates an optional field only when
     * the field exists and is not calculated or auto-numbered.
     * @param record SObject record to update.
     * @param fieldName Field API name.
     * @param fieldValue Value to assign.
     */
    private static void setOptionalField(SObject record, String fieldName, Object fieldValue) {

        Map<String, Schema.SObjectField> fieldMap = record.getSObjectType().getDescribe().fields.getMap();
        if (!fieldMap.containsKey(fieldName)) {
            return;
        }

        Schema.DescribeFieldResult fieldDescription = fieldMap.get(fieldName).getDescribe();

        if (
            !fieldDescription.isCalculated() &&
            !fieldDescription.isAutoNumber() &&
            (
                fieldDescription.isCreateable() ||
                fieldDescription.isUpdateable()
            )
        ) {
            record.put(fieldName, fieldValue);
        }
    }

    /**
     * @description Creates a Project associated with
     * the Client and Supervisor.
     * @param client Client Contact.
     * @param supervisor Supervisor User.
     * @return Project__c Created Project.
     */
    private static Project__c createProject(Contact client, User supervisor) {

        Project__c project = TestDataUtility.createProject(PROJECT_NAME, 10000, client.Id);
        setOptionalField(project, 'OwnerId', supervisor.Id);
        setOptionalField(project, 'Supervisor_User__c', supervisor.Id);
        setOptionalField(project, 'Supervisor_Email_Text_c__c', supervisor.Email);
        update project;
        return project;
    }

    /**
     * @description Retrieves an active Opportunity stage.
     * @return String Active Opportunity stage.
     */
    private static String getOpportunityStage() {

        List<OpportunityStage> stages = [SELECT MasterLabel FROM OpportunityStage WHERE IsActive = true AND IsClosed = false ORDER BY SortOrder ASC LIMIT 1];
        System.assert(!stages.isEmpty(), 'An active open Opportunity stage is required.');
        return stages[0].MasterLabel;
    }

    /**
     * @description Creates an Opportunity associated with
     * the Client and Supervisor.
     * @param client Client Contact.
     * @param supervisor Supervisor User.
     * @return Opportunity Created Opportunity.
     */
    private static Opportunity createOpportunity(Contact client,  User supervisor) {

        Opportunity opportunity = new Opportunity(
            Name = OPPORTUNITY_NAME,
            StageName = getOpportunityStage(),
            CloseDate = Date.today().addDays(30),
            AccountId = client.AccountId,
            OwnerId = supervisor.Id
        );

        Schema.RecordTypeInfo recordTypeInfo = Schema.SObjectType.Opportunity.getRecordTypeInfosByDeveloperName().get('Arelia');
        if (recordTypeInfo != null) {opportunity.RecordTypeId = recordTypeInfo.getRecordTypeId();}
        setOptionalField(opportunity, 'Primary_Contact__c', client.Id);
        setOptionalField(opportunity, 'Email__c', client.Email);
        setOptionalField(opportunity, 'Supervisor_User__c', supervisor.Id);
        setOptionalField(opportunity, 'Supervisor_User_Email__c', supervisor.Email);
        insert opportunity;
        return opportunity;
    }

    /**
     * @description Creates an unsaved support Case.
     * @param contactId Associated Contact Id.
     * @return Case Unsaved support Case.
     */
    private static Case buildTestCase(Id contactId) {

        Case supportCase = new Case(
            Subject = CASE_SUBJECT,
            Status = STATUS_NEW,
            Origin = 'Mobile App',
            Priority = 'Medium',
            ContactId = contactId
        );

        Schema.RecordTypeInfo recordTypeInfo = Schema.SObjectType.Case.getRecordTypeInfosByDeveloperName().get('Arelia');
        if (recordTypeInfo != null) {
            supportCase.RecordTypeId = recordTypeInfo.getRecordTypeId();
        }

        return supportCase;
    }

    /**
     * @description Builds a Project-stage support Case.
     * @param project Project associated with the Case.
     * @param client Client Contact.
     * @param supervisor Supervisor User.
     * @return Case Unsaved Project-stage Case.
     */
    private static Case buildProjectCase(Project__c project, Contact client, User supervisor) {

        Case supportCase = buildTestCase(client.Id);
        supportCase.Project__c = project.Id;
        supportCase.Supervisor_User__c = supervisor.Id;
        setOptionalField(supportCase, 'Project_Client_Email__c', client.Email);
        setOptionalField(supportCase, 'Supervisor_Email__c', supervisor.Email);
        return supportCase;
    }

    /**
     * @description Builds an Opportunity-stage support Case.
     * @param opportunity Opportunity associated with the Case.
     * @param client Client Contact.
     * @param supervisor Supervisor User.
     * @return Case Unsaved Opportunity-stage Case.
     */
    private static Case buildOpportunityCase(Opportunity opportunity, Contact client, User supervisor) {

        Case supportCase = buildTestCase(client.Id);
        supportCase.Opportunity__c = opportunity.Id;
        setOptionalField(supportCase, 'Client_Email__c', client.Email);
        setOptionalField(supportCase, 'Opportunity_Supervisor_Email__c', supervisor.Email);
        return supportCase;
    }

    /**
     * @description Retrieves a Case for assertions.
     * @param caseId Case record Id.
     * @return Case Persisted Case record.
     */
    private static Case getCase(Id caseId) {

        return [SELECT Id, Subject, Status, ContactId, Project__c,
                   Opportunity__c, Supervisor_User__c, Project_Client_Email__c, Supervisor_Email__c,
                   Client_Email__c, Opportunity_Supervisor_Email__c FROM Case WHERE Id = :caseId LIMIT 1];
    }

    // =====================================================
    // 1. PROJECT CASE CREATION AND CLOSURE
    // =====================================================

    /**
     * @description Verifies Project-stage case creation and closure processing through CaseTrigger.
     */
    @IsTest
    static void testCreationAndClosureSuccess() {

        User supervisor = getSupervisor();
        Contact client = createClient();
        Project__c project = createProject(client, supervisor);
        Case supportCase = buildProjectCase(project, client, supervisor);
        Test.startTest();
        insert supportCase;
        supportCase.Status = STATUS_CLOSED;
        update supportCase;
        Test.stopTest();
        Case updatedCase = getCase(supportCase.Id);
        System.assertEquals(STATUS_CLOSED, updatedCase.Status, 'Project Case should be closed.');
        System.assertEquals(project.Id, updatedCase.Project__c, 'Project relationship should be retained.');
        System.assertEquals(client.Id, updatedCase.ContactId, 'Client relationship should be retained.');
        System.assertEquals(supervisor.Id, updatedCase.Supervisor_User__c, 'Supervisor should be associated with the Case.');
        System.assertEquals(null, updatedCase.Opportunity__c, 'Opportunity should not be populated.');
    }

    // =====================================================
    // 2. OPPORTUNITY CASE CREATION AND CLOSURE
    // =====================================================

    /**
     * @description Verifies Opportunity-stage case creation and closure processing through CaseTrigger.
     */
    @IsTest
    static void testOpportunityCreationAndClosure() {

        User supervisor = getSupervisor();
        Contact client = createClient();
        Opportunity opportunity = createOpportunity(client, supervisor);
        Case supportCase = buildOpportunityCase(opportunity, client, supervisor);
        Test.startTest();
        insert supportCase;
        supportCase.Status = STATUS_CLOSED;
        update supportCase;
        Test.stopTest();
        Case updatedCase = getCase(supportCase.Id);
        System.assertEquals(STATUS_CLOSED, updatedCase.Status, 'Opportunity Case should be closed.');
        System.assertEquals(opportunity.Id, updatedCase.Opportunity__c, 'Opportunity relationship should be retained.');
        System.assertEquals(client.Id, updatedCase.ContactId, 'Client relationship should be retained.' );
        System.assertEquals(null, updatedCase.Project__c, 'Project should not be populated.');
    }

    // =====================================================
    // 3. PROJECT EMAIL TEMPLATE SELECTION
    // =====================================================

    /**
     * @description Verifies all Project-stage email template selection methods.
     */
    @IsTest
    static void testProjectTemplateSelection() {

        User supervisor = getSupervisor();
        Contact client = createClient();
        Project__c project = createProject(client, supervisor);
        Case supportCase = buildProjectCase(project, client, supervisor);
        Test.startTest();
        String creationClientTemplate = CaseCreationEmailHandler.getCreationClientTemplateName(supportCase);
        String creationSupervisorTemplate = CaseCreationEmailHandler.getCreationSupervisorTemplateName(supportCase);
        String closureClientTemplate = CaseCreationEmailHandler.getClosureClientTemplateName(supportCase);
        String closureSupervisorTemplate = CaseCreationEmailHandler.getClosureSupervisorTemplateName(supportCase);
        Test.stopTest();
        System.assertEquals(System.Label.Arelia_Client_Case_Template, creationClientTemplate, 'Incorrect Project client creation template.');
        System.assertEquals(System.Label.Arelia_Supervisor_Case_Template, creationSupervisorTemplate, 'Incorrect Project supervisor creation template.');
        System.assertEquals(System.Label.Arelia_Case_Closure_Client_Template, closureClientTemplate, 'Incorrect Project client closure template.');
        System.assertEquals(System.Label.Arelia_Case_Closure_Supervisor_Template, closureSupervisorTemplate, 'Incorrect Project supervisor closure template.');
    }

    // =====================================================
    // 4. OPPORTUNITY EMAIL TEMPLATE SELECTION
    // =====================================================

    /**
     * @description Verifies all Opportunity-stage email template selection methods.
     */
    @IsTest
    static void testOpportunityTemplateSelection() {

        User supervisor = getSupervisor();
        Contact client = createClient();
        Opportunity opportunity = createOpportunity(client, supervisor);
        Case supportCase = buildOpportunityCase(opportunity, client, supervisor);
        Test.startTest();
        String creationClientTemplate = CaseCreationEmailHandler.getCreationClientTemplateName(supportCase);
        String creationSupervisorTemplate = CaseCreationEmailHandler.getCreationSupervisorTemplateName(supportCase);
        String closureClientTemplate = CaseCreationEmailHandler.getClosureClientTemplateName(supportCase);
        String closureSupervisorTemplate = CaseCreationEmailHandler.getClosureSupervisorTemplateName(supportCase);
        Test.stopTest();
        System.assertEquals(System.Label.Arelia_Opportunity_Client_Case_Template, creationClientTemplate, 'Incorrect Opportunity client creation template.');
        System.assertEquals(System.Label.Arelia_Opportunity_Supervisor_Case_Template, creationSupervisorTemplate, 'Incorrect Opportunity supervisor creation template.');
        System.assertEquals(System.Label.Arelia_Opportunity_Case_Closure_Client_Template, closureClientTemplate, 'Incorrect Opportunity client closure template.');
        System.assertEquals(System.Label.Arelia_Opportunity_Case_Closure_Supervisor_Template, closureSupervisorTemplate, 'Incorrect Opportunity supervisor closure template.');
    }

    // =====================================================
    // 5. BOTH PROJECT AND OPPORTUNITY POPULATED
    // =====================================================

    /**
     * @description Verifies that Project templates take precedence when both relationships are populated.
     */
    @IsTest
    static void testBothRelationshipsTemplateSelection() {

        User supervisor = getSupervisor();
        Contact client = createClient();
        Project__c project = createProject(client, supervisor);
        Opportunity opportunity = createOpportunity(client, supervisor);
        Case supportCase = buildProjectCase(project, client, supervisor);
        supportCase.Opportunity__c = opportunity.Id;
        Test.startTest();
        String creationClientTemplate = CaseCreationEmailHandler.getCreationClientTemplateName(supportCase);
        String creationSupervisorTemplate = CaseCreationEmailHandler.getCreationSupervisorTemplateName(supportCase);
        String closureClientTemplate = CaseCreationEmailHandler.getClosureClientTemplateName(supportCase);
        String closureSupervisorTemplate = CaseCreationEmailHandler.getClosureSupervisorTemplateName(supportCase);
        Test.stopTest();
        System.assertEquals(System.Label.Arelia_Client_Case_Template, creationClientTemplate, 'Project client creation template should take precedence.');
        System.assertEquals(System.Label.Arelia_Supervisor_Case_Template, creationSupervisorTemplate, 'Project supervisor creation template should take precedence.');
        System.assertEquals(System.Label.Arelia_Case_Closure_Client_Template, closureClientTemplate, 'Project client closure template should take precedence.');
        System.assertEquals(System.Label.Arelia_Case_Closure_Supervisor_Template, closureSupervisorTemplate, 'Project supervisor closure template should take precedence.');
    }

    // =====================================================
    // 6. SUPERVISOR LINKING
    // =====================================================

    /**
     * @description Verifies automatic Supervisor User linking based on the Project supervisor email.
     */
    @IsTest
    static void testLinkSupervisorUser() {

        User supervisor = getSupervisor();
        Contact client = createClient();
        Project__c project = createProject(client, supervisor);
        Project__c persistedProject = [SELECT Id, Supervisor_Email_Text_c__c FROM Project__c WHERE Id = :project.Id LIMIT 1];
        System.assertEquals(supervisor.Email, persistedProject.Supervisor_Email_Text_c__c, 'Project supervisor email must match the test User.');
        Case supportCase = buildTestCase(client.Id);
        supportCase.Project__c = project.Id;
        System.assertEquals(null, supportCase.Supervisor_User__c, 'Supervisor should not be assigned before linking.');
        Test.startTest();
        CaseCreationEmailHandler.linkSupervisorUser(new List<Case>{ supportCase });
        Test.stopTest();
        System.assertEquals(supervisor.Id, supportCase.Supervisor_User__c, 'Supervisor should be linked using the Project email.');
    }

    // =====================================================
    // 7. BULK SUPERVISOR LINKING
    // =====================================================

    /**
     * @description Verifies Supervisor linking for multiple Cases, including a Case without a Project.
     */
    @IsTest
    static void testBulkSupervisorLinking() {

        User supervisor = getSupervisor();
        Contact client = createClient();
        Project__c project = createProject(client, supervisor);
        Case firstCase = buildTestCase(client.Id);
        firstCase.Project__c = project.Id;
        Case secondCase = buildTestCase(client.Id);
        secondCase.Project__c = project.Id;
        Case caseWithoutProject = buildTestCase(client.Id);
        List<Case> supportCases = new List<Case>{firstCase, secondCase, caseWithoutProject};
        Test.startTest();
        CaseCreationEmailHandler.linkSupervisorUser(supportCases);
        Test.stopTest();
        System.assertEquals(supervisor.Id, firstCase.Supervisor_User__c, 'First Case should receive the Supervisor.');
        System.assertEquals(supervisor.Id, secondCase.Supervisor_User__c, 'Second Case should receive the Supervisor.');
        System.assertEquals(null, caseWithoutProject.Supervisor_User__c, 'Case without a Project should remain unchanged.');
    }

    // =====================================================
    // 8. NON-CLOSURE UPDATE
    // =====================================================

    /**
     * @description Verifies that updating a Case without closing it does not change its status.
     */
    @IsTest
    static void testUpdateOtherStatus() {

        User supervisor = getSupervisor();
        Contact client = createClient();
        Project__c project = createProject(client, supervisor);
        Case supportCase = buildProjectCase(project, client, supervisor);
        insert supportCase;
        Test.startTest();
        Integer futureCallsBefore = Limits.getFutureCalls();
        supportCase.Subject = 'Updated Subject';
        update supportCase;
        Integer futureCallsAfter = Limits.getFutureCalls();
        Test.stopTest();
        Case updatedCase = getCase(supportCase.Id);
        System.assertEquals('Updated Subject', updatedCase.Subject, 'Case subject should be updated.');
        System.assertEquals(STATUS_NEW, updatedCase.Status, 'Case status should remain New.');
        System.assertEquals(futureCallsBefore, futureCallsAfter, 'A non-closure update should not enqueue a future email.');
    }

    // =====================================================
    // 9. ALREADY CLOSED CASE UPDATE
    // =====================================================

    /**
     * @description Verifies that updating an already closed Case does not enqueue another closure email.
     */
    @IsTest
    static void testAlreadyClosedCaseUpdate() {

        User supervisor = getSupervisor();
        Contact client = createClient();
        Project__c project = createProject(client, supervisor);
        Case supportCase = buildProjectCase(project, client, supervisor);
        insert supportCase;
        supportCase.Status = STATUS_CLOSED;
        update supportCase;
        Test.startTest();
        Integer futureCallsBefore = Limits.getFutureCalls();
        supportCase.Subject = 'Closed Case Updated';
        update supportCase;
        Integer futureCallsAfter = Limits.getFutureCalls();
        Test.stopTest();
        Case updatedCase = getCase(supportCase.Id);
        System.assertEquals(STATUS_CLOSED, updatedCase.Status, 'Case should remain closed.');
        System.assertEquals('Closed Case Updated', updatedCase.Subject, 'Closed Case subject should be updated.');
        System.assertEquals(futureCallsBefore, futureCallsAfter, 'Duplicate closure email should not be enqueued.');
    }

    // =====================================================
    // 10. MISSING PROJECT AND OPPORTUNITY
    // =====================================================

    /**
     * @description Verifies handling of a Case without Project or Opportunity relationships.
     */
    @IsTest
    static void testMissingDataAndNoProject() {

        Contact client = createClient();
        Case supportCase = buildTestCase(client.Id);
        Test.startTest();
        insert supportCase;
        supportCase.Status = STATUS_CLOSED;
        update supportCase;
        Test.stopTest();
        Case updatedCase = getCase(supportCase.Id);
        System.assertEquals(STATUS_CLOSED, updatedCase.Status, 'Case should be closed successfully.');
        System.assertEquals(null, updatedCase.Project__c, 'Project should remain null.');
        System.assertEquals(null, updatedCase.Opportunity__c, 'Opportunity should remain null.');
        System.assertEquals(null, updatedCase.Supervisor_User__c, 'Supervisor should remain null.');
    }

    // =====================================================
    // 11. MISSING CONTACTS
    // =====================================================

    /**
     * @description Verifies that email handlers return gracefully when no Contact records are available.
     */
    @IsTest
    static void testMissingContacts() {

        Integer contactCount = [SELECT COUNT() FROM Contact];
        System.assertEquals(0, contactCount, 'No Contact records should exist for this test.');
        Set<Id> caseIds = new Set<Id>();
        Test.startTest();
        Integer futureCallsBefore = Limits.getFutureCalls();
        CaseCreationEmailHandler.sendProjectEmails(caseIds);
        CaseCreationEmailHandler.sendClosureEmails(caseIds);
        Integer futureCallsAfter = Limits.getFutureCalls();
        Test.stopTest();
        System.assertEquals(futureCallsBefore + 2, futureCallsAfter, 'Both email handlers should be scheduled.');
        System.assertEquals(0, [SELECT COUNT() FROM Contact], 'Email handlers should not create Contact records.');
    }

    // =====================================================
    // 12. MISSING EMAIL TEMPLATES
    // =====================================================

    /**
     * @description Verifies graceful handling when the configured email templates are unavailable.
     */
    @IsTest
    static void testMissingTemplates() {

        Set<String> templateNames = getTemplateNames();
        System.runAs(new User(Id = UserInfo.getUserId())) {

            List<EmailTemplate> templatesToDelete = [SELECT Id FROM EmailTemplate WHERE DeveloperName IN :templateNames];
            if (!templatesToDelete.isEmpty()) {
                delete templatesToDelete;
            }
        }

        User supervisor = getSupervisor();
        Contact client = createClient();
        Project__c project = createProject(client, supervisor);
        Case supportCase = buildProjectCase(project, client, supervisor);
        Test.startTest();
        insert supportCase;
        supportCase.Status = STATUS_CLOSED;
        update supportCase;
        Test.stopTest();
        Case updatedCase = getCase(supportCase.Id);
        System.assertEquals(STATUS_CLOSED, updatedCase.Status, 'Case closure should succeed without templates.');
        System.assertEquals(project.Id, updatedCase.Project__c, 'Project association should remain unchanged.');
        System.assertEquals(0, [SELECT COUNT() FROM EmailTemplate WHERE DeveloperName IN :templateNames], 'Configured email templates should be unavailable.');
    }

    // =====================================================
    // 13. EMPTY SUPERVISOR LINKING INPUT
    // =====================================================

    /**
     * @description Verifies that an empty Case list is handled without unnecessary SOQL queries.
     */
    @IsTest
    static void testEmptySupervisorLinking() {

        List<Case> supportCases = new List<Case>();
        Test.startTest();
        Integer queriesBefore = Limits.getQueries();
        CaseCreationEmailHandler.linkSupervisorUser(supportCases);
        Integer queriesAfter = Limits.getQueries();
        Test.stopTest();
        System.assertEquals(queriesBefore, queriesAfter, 'An empty Case list should not execute SOQL.');
        System.assertEquals(0, supportCases.size(), 'The empty Case list should remain unchanged.');
    }

    // =====================================================
    // 14. EMPTY CASE IDS
    // =====================================================

    /**
     * @description Verifies both future email methods when the Case Id collection is empty.
     */
    @IsTest
    static void testEmptyCaseIds() {

        Contact client = createClient();
        Set<Id> caseIds = new Set<Id>();
        Test.startTest();
        Integer futureCallsBefore = Limits.getFutureCalls();
        CaseCreationEmailHandler.sendProjectEmails(caseIds);
        CaseCreationEmailHandler.sendClosureEmails(caseIds);
        Integer futureCallsAfter = Limits.getFutureCalls();
        Test.stopTest();
        System.assertEquals(futureCallsBefore + 2, futureCallsAfter, 'Both future email methods should be scheduled.');
        System.assertNotEquals(null, client.Id, 'The test Contact should exist.');
        System.assertEquals(0, [SELECT COUNT() FROM Case], 'Empty Case Id input should not create Cases.');
    }

    // =====================================================
    // 15. NULL INPUT HANDLING
    // =====================================================

    /**
     * @description Verifies graceful handling of null input without empty catch blocks in the test class.
     */
    @IsTest
    static void testExceptions() {

        Contact client = createClient();
        Test.startTest();
        Integer queriesBefore = Limits.getQueries();
        CaseCreationEmailHandler.linkSupervisorUser(null);
        Integer queriesAfter = Limits.getQueries();
        Integer futureCallsBefore = Limits.getFutureCalls();
        CaseCreationEmailHandler.sendProjectEmails(null);
        CaseCreationEmailHandler.sendClosureEmails(null);
        Integer futureCallsAfter = Limits.getFutureCalls();
        Test.stopTest();
        System.assertEquals(queriesBefore, queriesAfter, 'Null supervisor input should not execute SOQL.');
        System.assertEquals(futureCallsBefore + 2, futureCallsAfter, 'Both future methods should accept null input.');
        System.assertNotEquals(null, client.Id, 'The test Contact should remain available.');
    }

    // =====================================================
    // 16. MIXED PROJECT AND OPPORTUNITY CASES
    // =====================================================

    /**
     * @description Verifies bulk creation and closure processing for both types of support Cases.
     */
    @IsTest
    static void testMixedCaseCreationAndClosure() {

        User supervisor = getSupervisor();
        Contact client = createClient();
        Project__c project = createProject(client, supervisor);
        Opportunity opportunity = createOpportunity(client, supervisor);
        Case projectCase = buildProjectCase(project, client, supervisor);
        Case opportunityCase = buildOpportunityCase(opportunity, client, supervisor);
        List<Case> supportCases = new List<Case>{projectCase, opportunityCase};
        Test.startTest();
        insert supportCases;
        for (Case supportCase : supportCases) {
            supportCase.Status = STATUS_CLOSED;
        }
        update supportCases;
        Test.stopTest();
        Set<Id> caseIds = new Set<Id>{projectCase.Id, opportunityCase.Id};
        Map<Id, Case> updatedCases = new Map<Id, Case>(
            [SELECT Id, Status, Project__c, Opportunity__c, ContactId FROM Case WHERE Id IN :caseIds]
        );
        System.assertEquals(2, updatedCases.size(), 'Both support Cases should exist.');
        System.assertEquals(STATUS_CLOSED, updatedCases.get(projectCase.Id).Status, 'Project Case should be closed.');
        System.assertEquals(STATUS_CLOSED, updatedCases.get(opportunityCase.Id).Status, 'Opportunity Case should be closed.');
        System.assertEquals(project.Id, updatedCases.get(projectCase.Id).Project__c, 'Project relationship should be retained.');
        System.assertEquals(opportunity.Id, updatedCases.get(opportunityCase.Id).Opportunity__c, 'Opportunity relationship should be retained.');
        System.assertEquals(null, updatedCases.get(projectCase.Id).Opportunity__c, 'Project Case should not have an Opportunity.');
        System.assertEquals(null, updatedCases.get(opportunityCase.Id).Project__c, 'Opportunity Case should not have a Project.');
    }
}