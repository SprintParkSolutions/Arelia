@RestResource(urlMapping='/arelia/lead-support-case-context')
global without sharing class AreliaLeadSupportCaseContextApi {

    @HttpGet
    global static void getContext() {
        try {
            String leadId = RestContext.request.params.get('leadId');

            if (String.isBlank(leadId)) {
                respond(400, false, 'leadId is required', null);
                return;
            }

            List<Lead> leadRecords = [
                SELECT Id, IsConverted, ConvertedContactId
                FROM Lead
                WHERE Id = :leadId
                LIMIT 1
            ];

            if (leadRecords.isEmpty()) {
                respond(
                    404,
                    false,
                    'Lead was not found for this session',
                    null
                );
                return;
            }

            Lead leadRecord = leadRecords[0];

            List<String> issueTypes = getIssueTypes();
            List<String> priorities = getPriorities();

            if (!leadRecord.IsConverted ||
                leadRecord.ConvertedContactId == null) {
                respond(
                    200,
                    true,
                    'No converted Contact is available',
                    new Map<String, Object>{
                        'projects' => new List<Object>(),
                        'opportunities' => new List<Object>(),
                        'issueTypes' => issueTypes,
                        'priorities' => priorities
                    }
                );
                return;
            }

            Id contactId = leadRecord.ConvertedContactId;

            List<Project__c> projects = [
                SELECT Id,
                       Name,
                       Project_Name__c,
                       Project_Status__c
                FROM Project__c
                WHERE Client__c = :contactId
                ORDER BY CreatedDate DESC
            ];

            List<Opportunity> opportunities = [
                SELECT Id, Name, StageName
                FROM Opportunity
                WHERE Primary_Contact__c = :contactId
                ORDER BY CreatedDate DESC
            ];

            Set<Id> linkedOpportunityIds = new Set<Id>();
            List<Object> projectData = new List<Object>();

            for (Project__c project : projects) {
                if (project.Project_Name__c != null) {
                    linkedOpportunityIds.add(project.Project_Name__c);
                }

                projectData.add(new Map<String, Object>{
                    'id' => project.Id,
                    'name' => project.Name,
                    'opportunityId' => project.Project_Name__c,
                    'status' => project.Project_Status__c,
                    'kind' => 'project'
                });
            }

            List<Object> opportunityData = new List<Object>();

            for (Opportunity opportunity : opportunities) {
                if (!linkedOpportunityIds.contains(opportunity.Id)) {
                    opportunityData.add(new Map<String, Object>{
                        'id' => opportunity.Id,
                        'name' => opportunity.Name,
                        'status' => opportunity.StageName,
                        'kind' => 'opportunity'
                    });
                }
            }

            respond(
                200,
                true,
                'Context loaded successfully',
                new Map<String, Object>{
                    'projects' => projectData,
                    'opportunities' => opportunityData,
                    'issueTypes' => issueTypes,
                    'priorities' => priorities
                }
            );
        } catch (Exception ex) {
            respond(500, false, ex.getMessage(), null);
        }
    }

    private static List<String> getIssueTypes() {
        List<String> values = new List<String>();

        for (Schema.PicklistEntry item :
            Case.Issue_Type__c.getDescribe().getPicklistValues()) {
            if (item.isActive()) {
                values.add(item.getValue());
            }
        }

        return values;
    }

    private static List<String> getPriorities() {
        List<String> values = new List<String>();

        for (Schema.PicklistEntry item :
            Case.Priority.getDescribe().getPicklistValues()) {
            if (item.isActive()) {
                values.add(item.getValue());
            }
        }

        return values;
    }

    private static void respond(
        Integer statusCode,
        Boolean success,
        String message,
        Map<String, Object> data
    ) {
        RestContext.response.statusCode = statusCode;
        RestContext.response.addHeader(
            'Content-Type',
            'application/json'
        );

        Map<String, Object> responseBody =
            new Map<String, Object>{
                'success' => success,
                'message' => message
            };

        if (data != null) {
            responseBody.putAll(data);
        }

        RestContext.response.responseBody =
            Blob.valueOf(JSON.serialize(responseBody));
    }
}