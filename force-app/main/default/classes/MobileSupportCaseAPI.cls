/**

* Creates portal support cases and lists cases for a Contact.

*/

@RestResource(urlMapping='/mobileSupportCase')

global without sharing class MobileSupportCaseAPI {

    global class CaseResponse {

        public String caseNumber;

        public Boolean success;

        public String caseId;

        public String message;

    }
 
    global class CaseDTO {

        public String caseId;

        public String caseNumber;

        public String subject;

        public String description;

        public String status;

        public Boolean isClosed;

        public String priority;

        public String category;

        public String createdDate;

        public String projectId;

        public String projectName;

        public String opportunityId;

        public String opportunityName;

    }
 
    global class CaseListResponse {

        public Boolean success;

        public String message;

        public List<CaseDTO> cases;

    }
 
    @HttpPost

    global static CaseResponse createCase() {

        CaseResponse response = new CaseResponse();

        response.success = false;
 
        try {

            String body = RestContext.request.requestBody?.toString();

            Map<String, Object> data = String.isBlank(body)

                ? new Map<String, Object>()

                : (Map<String, Object>) JSON.deserializeUntyped(body);
 
            String contactId = (String) data.get('contactId');

            String subject = (String) data.get('subject');

            String projectId = (String) data.get('projectId');

            String opportunityId = (String) data.get('opportunityId');

            if (String.isBlank(contactId)) {

                response.message = 'Contact Id is required.';

                return response;

            }

            if (String.isBlank(subject)) {

                response.message = 'Subject is required.';

                return response;

            }

            if (String.isNotBlank(opportunityId)) {

                if (String.isNotBlank(projectId)) {

                    response.message = 'Select either a Project or an Opportunity.';

                    return response;

                }

                if (!isContactOpportunity(opportunityId, contactId)) {

                    response.message = 'The selected Opportunity is unavailable for this Contact.';

                    return response;

                }

            }
 
            Schema.RecordTypeInfo arelia = Schema.SObjectType.Case

                .getRecordTypeInfosByDeveloperName().get('Arelia');

            if (arelia == null) {

                response.message = 'Arelia record type not found on Case object';

                return response;

            }
 
            String priority = (String) data.get('priority');

            String category = (String) data.get('category');

            String otherCategory = (String) data.get('otherCategory');

            Case supportCase = new Case(

                RecordTypeId = arelia.getRecordTypeId(),

                Subject = subject,

                Description = (String) data.get('description'),

                Priority = String.isBlank(priority) ? 'Medium' : priority,

                Origin = 'Mobile App',

                ContactId = contactId,

                Status = 'New'

            );

            if (String.isNotBlank(category)) {

                supportCase.Type = category;

            }

            if (category == 'Other' && String.isNotBlank(otherCategory)) {

                supportCase.Other_Category__c = otherCategory;

            }

            if (String.isNotBlank(projectId)) {

                supportCase.Project__c = projectId;

            }

            if (String.isNotBlank(opportunityId)) {

                supportCase.Opportunity__c = opportunityId;

            }
 
            insert supportCase;

            response.caseId = supportCase.Id;

            response.caseNumber = [SELECT CaseNumber FROM Case WHERE Id = :supportCase.Id].CaseNumber;

            response.success = true;

            response.message = 'Case created successfully';

        } catch (Exception ex) {

            response.message = ex.getMessage();

        }

        return response;

    }
 
    private static Boolean isContactOpportunity(Id opportunityId, Id contactId) {

        return !ArchitectureDesignSiteNotificationApi.getAuthorizedOpportunities(contactId, opportunityId).isEmpty();

    }
 
    @HttpGet

    global static CaseListResponse getCases() {

        CaseListResponse response = new CaseListResponse();

        response.success = false;

        response.cases = new List<CaseDTO>();
 
        try {

            String contactId = RestContext.request.params.get('contactId');

            if (String.isBlank(contactId)) {

                response.message = 'Contact Id is required.';

                return response;

            }
 
            for (Case record : [

                SELECT Id, CaseNumber, Subject, Description, Status, IsClosed, Priority, Type,

                    CreatedDate, Project__c, Project__r.Name, Opportunity__c, Opportunity__r.Name

                FROM Case WHERE ContactId = :contactId ORDER BY CreatedDate DESC

            ]) {

                CaseDTO item = new CaseDTO();

                item.caseId = record.Id;

                item.caseNumber = record.CaseNumber;

                item.subject = record.Subject;

                item.description = record.Description;

                item.status = record.Status;

                item.isClosed = record.IsClosed;

                item.priority = record.Priority;

                item.category = record.Type;

                item.createdDate = String.valueOf(record.CreatedDate);

                item.projectId = record.Project__c;

                item.projectName = record.Project__r?.Name;

                item.opportunityId = record.Opportunity__c;

                item.opportunityName = record.Opportunity__r?.Name;

                response.cases.add(item);

            }

            response.success = true;

            response.message = 'Success';

        } catch (Exception ex) {

            response.message = ex.getMessage();

        }

        return response;

    }

}