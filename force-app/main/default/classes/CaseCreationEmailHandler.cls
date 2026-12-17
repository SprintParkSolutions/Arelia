public without sharing class CaseCreationEmailHandler {
    private static Id getAreliaOrgWideEmailId() {
        try {
            String orgWideEmail = System.Label.Arelia_OWD;
            List<OrgWideEmailAddress> orgWideEmails = [SELECT Id FROM OrgWideEmailAddress WHERE Address = :orgWideEmail LIMIT 1];
            if (!orgWideEmails.isEmpty()) {return orgWideEmails[0].Id;}
        } catch (Exception ex) {
            System.debug(LoggingLevel.ERROR, 'Error retrieving org-wide email: ' + ex.getMessage());
        }

        return null;
    }

    public static void linkSupervisorUser(List<Case> newCases) {
        try {
            Set<Id> projectIds = new Set<Id>();
            for (Case c : newCases) {
                if (c.Project__c != null) {
                    projectIds.add(c.Project__c);
                }
            }

            if (projectIds.isEmpty()) return;

            Map<Id, Project__c> projectMap = new Map<Id, Project__c>(
                [SELECT Id, Supervisor_Email_Text_c__c FROM Project__c WHERE Id IN :projectIds]
            );

            Set<String> supervisorEmails = new Set<String>();
            for (Project__c p : projectMap.values()) {
                if (String.isNotBlank(p.Supervisor_Email_Text_c__c)) {
                    supervisorEmails.add(p.Supervisor_Email_Text_c__c);
                }
            }

            Map<String, Id> emailToUserIdMap = new Map<String, Id>();
            if (!supervisorEmails.isEmpty()) {
                for (User u : [SELECT Id, Email FROM User WHERE Email IN :supervisorEmails AND IsActive = true]) {
                    emailToUserIdMap.put(u.Email, u.Id);
                }
            }

            for (Case c : newCases) {
                if (c.Project__c != null && projectMap.containsKey(c.Project__c)) {
                    String supEmail = projectMap.get(c.Project__c).Supervisor_Email_Text_c__c;
                    if (supEmail != null && emailToUserIdMap.containsKey(supEmail)) {
                        c.Supervisor_User__c = emailToUserIdMap.get(supEmail);
                    }
                }
            }
        } catch (Exception e) {
            System.debug('Error linking Supervisor User: ' + e.getMessage());
        }
    }

    @future(callout=true)
    public static void sendProjectEmails(Set<Id> caseIds) {
        try {
            List<Case> caseList = [
                SELECT Id, Project__c, Project_Client_Email__c, Supervisor_Email__c,
                    Opportunity__c, ContactId, Client_Email__c, Opportunity_Supervisor_Email__c
                FROM Case
                WHERE Id IN :caseIds
            ];

            Set<String> templateNames = new Set<String>{
                System.Label.Arelia_Client_Case_Template,
                System.Label.Arelia_Opportunity_Client_Case_Template,
                System.Label.Arelia_Supervisor_Case_Template,
                System.Label.Arelia_Opportunity_Supervisor_Case_Template
            };
            Map<String, Id> templateMap = new Map<String, Id>();
            for (EmailTemplate et : [
                SELECT Id, DeveloperName FROM EmailTemplate
                WHERE DeveloperName IN :templateNames
            ]) {
                templateMap.put(et.DeveloperName, et.Id);
            }

            if (templateMap.isEmpty()) return;

            List<String> managerEmails = new List<String>();
            if (String.isNotBlank(System.Label.Arelia_Living_Enrollment_Members)) {
                managerEmails = System.Label.Arelia_Living_Enrollment_Members.split(',');
            }

            Contact dummyContact;
            try {
                dummyContact = [SELECT Id, Email FROM Contact LIMIT 1];
            } catch (Exception e) {
                System.debug('No Contact found in Org.');
                return;
            }

            Id orgWideEmailId = getAreliaOrgWideEmailId();

            List<Messaging.SingleEmailMessage> mailsToSend = new List<Messaging.SingleEmailMessage>();

            for (Case c : caseList) {
                String clientTemplateName = getCreationClientTemplateName(c);
                Boolean opportunityOnly = isOpportunityOnly(c);
                String clientEmail = opportunityOnly ? c.Client_Email__c : c.Project_Client_Email__c;
                if (String.isNotBlank(clientEmail) && templateMap.containsKey(clientTemplateName)) {
                    Messaging.SingleEmailMessage clientMail = new Messaging.SingleEmailMessage();
                    clientMail.setTemplateId(templateMap.get(clientTemplateName));
                    clientMail.setWhatId(c.Id);
                    clientMail.setTargetObjectId(
                        opportunityOnly && c.ContactId != null ? c.ContactId : dummyContact.Id
                    );
                    clientMail.setTreatTargetObjectAsRecipient(false);
                    clientMail.setToAddresses(new List<String>{clientEmail});
                    if (orgWideEmailId != null) clientMail.setOrgWideEmailAddressId(orgWideEmailId);
                    clientMail.setSaveAsActivity(false);
                    mailsToSend.add(clientMail);
                }

                String supervisorTemplateName = getCreationSupervisorTemplateName(c);
                String supervisorEmail = opportunityOnly ? c.Opportunity_Supervisor_Email__c : c.Supervisor_Email__c;
                if (String.isNotBlank(supervisorEmail) && templateMap.containsKey(supervisorTemplateName)) {
                    Messaging.SingleEmailMessage supervisorMail = new Messaging.SingleEmailMessage();
                    supervisorMail.setTemplateId(templateMap.get(supervisorTemplateName));
                    supervisorMail.setWhatId(c.Id);
                    supervisorMail.setTargetObjectId(
                        opportunityOnly && c.ContactId != null ? c.ContactId : dummyContact.Id
                    );
                    supervisorMail.setTreatTargetObjectAsRecipient(false);
                    supervisorMail.setToAddresses(new List<String>{supervisorEmail});
                    if (!managerEmails.isEmpty()) {
                        supervisorMail.setCcAddresses(managerEmails);
                    }
                    if (orgWideEmailId != null) supervisorMail.setOrgWideEmailAddressId(orgWideEmailId);
                    supervisorMail.setSaveAsActivity(false);
                    mailsToSend.add(supervisorMail);
                }
            }

            if (!mailsToSend.isEmpty()) {
                Messaging.sendEmail(mailsToSend, false);
            }
        } catch (Exception ex) {
            System.debug('Email Handler Error: ' + ex.getMessage());
        }
    }

    private static Boolean isOpportunityOnly(Case supportCase) {
        return supportCase.Project__c == null && supportCase.Opportunity__c != null;
    }

    @TestVisible
    private static String getCreationClientTemplateName(Case supportCase) {
        return isOpportunityOnly(supportCase)
            ? System.Label.Arelia_Opportunity_Client_Case_Template
            : System.Label.Arelia_Client_Case_Template;
    }

    @TestVisible
    private static String getCreationSupervisorTemplateName(Case supportCase) {
        return isOpportunityOnly(supportCase)
            ? System.Label.Arelia_Opportunity_Supervisor_Case_Template
            : System.Label.Arelia_Supervisor_Case_Template;
    }

    @TestVisible
    private static String getClosureClientTemplateName(Case supportCase) {
        return isOpportunityOnly(supportCase)
            ? System.Label.Arelia_Opportunity_Case_Closure_Client_Template
            : System.Label.Arelia_Case_Closure_Client_Template;
    }

    @TestVisible
    private static String getClosureSupervisorTemplateName(Case supportCase) {
        return isOpportunityOnly(supportCase)
            ? System.Label.Arelia_Opportunity_Case_Closure_Supervisor_Template
            : System.Label.Arelia_Case_Closure_Supervisor_Template;
    }

    @future(callout=true)
    public static void sendClosureEmails(Set<Id> caseIds) {
        try {
            List<Case> caseList = [
                SELECT Id, Project__c, Project_Client_Email__c, Supervisor_Email__c,
                    Opportunity__c, ContactId, Client_Email__c, Opportunity_Supervisor_Email__c
                FROM Case
                WHERE Id IN :caseIds
            ];

            Set<String> templateNames = new Set<String>{
                System.Label.Arelia_Case_Closure_Client_Template,
                System.Label.Arelia_Opportunity_Case_Closure_Client_Template,
                System.Label.Arelia_Case_Closure_Supervisor_Template,
                System.Label.Arelia_Opportunity_Case_Closure_Supervisor_Template
            };
            Map<String, Id> templateMap = new Map<String, Id>();
            for (EmailTemplate et : [
                SELECT Id, DeveloperName FROM EmailTemplate
                WHERE DeveloperName IN :templateNames
            ]) {
                templateMap.put(et.DeveloperName, et.Id);
            }

            if (templateMap.isEmpty()) return;

            List<String> managerEmails = new List<String>();
            if (String.isNotBlank(System.Label.Arelia_Living_Enrollment_Members)) {
                managerEmails = System.Label.Arelia_Living_Enrollment_Members.split(',');
            }

            Contact dummyContact;
            try {
                dummyContact = [SELECT Id, Email FROM Contact LIMIT 1];
            } catch (Exception e) {
                System.debug('No Contact found in Org.');
                return;
            }

            Id orgWideEmailId = getAreliaOrgWideEmailId();

            List<Messaging.SingleEmailMessage> mailsToSend = new List<Messaging.SingleEmailMessage>();

            for (Case c : caseList) {
                String clientTemplateName = getClosureClientTemplateName(c);
                Boolean opportunityOnly = isOpportunityOnly(c);
                String clientEmail = opportunityOnly ? c.Client_Email__c : c.Project_Client_Email__c;
                if (String.isNotBlank(clientEmail) && templateMap.containsKey(clientTemplateName)) {
                    Messaging.SingleEmailMessage clientMail = new Messaging.SingleEmailMessage();
                    clientMail.setTemplateId(templateMap.get(clientTemplateName));
                    clientMail.setWhatId(c.Id);
                    clientMail.setTargetObjectId(
                        opportunityOnly && c.ContactId != null ? c.ContactId : dummyContact.Id
                    );
                    clientMail.setTreatTargetObjectAsRecipient(false);
                    clientMail.setToAddresses(new List<String>{clientEmail});
                    if (orgWideEmailId != null) clientMail.setOrgWideEmailAddressId(orgWideEmailId);
                    clientMail.setSaveAsActivity(false);
                    mailsToSend.add(clientMail);
                }

                String supervisorTemplateName = getClosureSupervisorTemplateName(c);
                String supervisorEmail = opportunityOnly ? c.Opportunity_Supervisor_Email__c : c.Supervisor_Email__c;
                if (String.isNotBlank(supervisorEmail) && templateMap.containsKey(supervisorTemplateName)) {
                    Messaging.SingleEmailMessage supervisorMail = new Messaging.SingleEmailMessage();
                    supervisorMail.setTemplateId(templateMap.get(supervisorTemplateName));
                    supervisorMail.setWhatId(c.Id);
                    supervisorMail.setTargetObjectId(
                        opportunityOnly && c.ContactId != null ? c.ContactId : dummyContact.Id
                    );
                    supervisorMail.setTreatTargetObjectAsRecipient(false);
                    supervisorMail.setToAddresses(new List<String>{supervisorEmail});
                    if (!managerEmails.isEmpty()) {
                        supervisorMail.setCcAddresses(managerEmails);
                    }
                    if (orgWideEmailId != null) supervisorMail.setOrgWideEmailAddressId(orgWideEmailId);
                    supervisorMail.setSaveAsActivity(false);
                    mailsToSend.add(supervisorMail);
                }
            }

            if (!mailsToSend.isEmpty()) {
                for (Messaging.SendEmailResult result : Messaging.sendEmail(mailsToSend, false)) {
                    if (!result.isSuccess()) {
                        for (Messaging.SendEmailError error : result.getErrors()) {
                            System.debug(LoggingLevel.ERROR, 'Closure email failed: ' + error.getStatusCode());
                        }
                    }
                }
            }
        } catch (Exception ex) {
            System.debug('Closure Email Handler Error: ' + ex.getMessage());
        }
    }
}