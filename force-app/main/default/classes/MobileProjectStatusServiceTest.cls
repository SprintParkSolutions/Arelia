/**
 * @description Test class for MobileProjectStatusService RestResource.
 * Covers Project and Vendor details, project type, weekly update
 * external link, request validation and exception handling.
 */
@IsTest
private class MobileProjectStatusServiceTest {

    private static final String API_URI = '/services/apexrest/mobileProjectStatus';
    private static final String CLIENT_EMAIL = 'john.doe@test.com';
    private static final String WEEKLY_UPDATE_LINK = 'https://drive.google.com/file/d/testWeeklyUpdate/view';

    /**
     * @description Creates isolated test data for Project and Vendor Assignment retrieval.
     */
    @TestSetup
    static void setup() {

        Contact testContact = TestDataUtility.createContact('Doe', CLIENT_EMAIL, 'pass123');
        Project__c proj1 = TestDataUtility.createProject('Modern Villa', 50000, testContact.Id);
        proj1.Weekly_Update_External_Link__c = WEEKLY_UPDATE_LINK;
        update proj1;
        Vendor__c vend = TestDataUtility.createVendor('Premium Steel', 'Server Room Setup', 'steel@test.com');
        Vendor_Assignment__c va = new Vendor_Assignment__c(
            Project__c = proj1.Id,
            Vendor__c = vend.Id,
            Status__c = 'In-Progress',
            Completion__c = 75.5,
            Vendor_Work_Start_Date__c = Date.today(),
            Vendor_Work_End_Date__c = Date.today().addDays(10),
            Vendor_Tasks_Remaining_Percentage__c = 24.5
        );

        insert va;
    }

    /**
     * @description Configures the REST request and response.
     * @param requestBody JSON request body.
     */
    private static void setupRestRequest(String requestBody) {

        RestRequest req = new RestRequest();
        req.requestURI = API_URI;
        req.httpMethod = 'POST';
        req.requestBody = Blob.valueOf(requestBody);
        RestContext.request = req;
        RestContext.response = new RestResponse();
    }

    /**
    * @description Tests successful retrieval of Project
    * and Vendor Assignment details.
    */
    @IsTest
    static void testGetProjectsSuccess() {

        Contact con = [SELECT Id FROM Contact WHERE Email = :CLIENT_EMAIL LIMIT 1];
        Project__c expectedProject = [
            SELECT Id, Name, Status__c, Supervisor_Estimated_Budget__c,
                Start_Date__c, Estimated_End_Date__c, Project_Completion_Status__c,
                Type_Of_Project__c, Interior_Project_Type__r.Name, Weekly_Update_External_Link__c
            FROM Project__c WHERE Client__c = :con.Id LIMIT 1
        ];
        Vendor_Assignment__c expectedVendor = [SELECT Id, Vendor_Tasks_Remaining_Percentage__c FROM Vendor_Assignment__c WHERE Project__c = :expectedProject.Id LIMIT 1];
        setupRestRequest(JSON.serialize(new Map<String, String>{'contactId' => String.valueOf(con.Id)}));
        Test.startTest();
        MobileProjectStatusService.ResponseDTO response = MobileProjectStatusService.getProjects();
        Test.stopTest();
        Assert.isTrue(response.success, 'The service should return success.');
        Assert.areEqual('Success', response.message, 'Success message mismatch.');
        Assert.areEqual(1, response.projects.size(), 'Exactly one Project should be returned.');
        MobileProjectStatusService.ProjectDTO pDto = response.projects[0];
        assertProjectDetails(expectedProject, pDto);
        Assert.areEqual(1, pDto.vendors.size(), 'Exactly one Vendor should be returned.');
        assertVendorDetails(expectedVendor, pDto.vendors[0]);
    }

    /**
     * @description Verifies all Project DTO field mappings.
     * @param expectedProject Persisted Project record.
     * @param pDto Project DTO returned by the service.
     */
    private static void assertProjectDetails(Project__c expectedProject, MobileProjectStatusService.ProjectDTO pDto) {

        Assert.areEqual(String.valueOf(expectedProject.Id), pDto.projectId, 'Project Id mismatch.');
        Assert.areEqual('Modern Villa', pDto.projectName, 'Project name mismatch.');
        Assert.areEqual(expectedProject.Status__c, pDto.projectStatus, 'Project status mismatch.');
        Assert.areEqual(expectedProject.Supervisor_Estimated_Budget__c, pDto.budget, 'Project budget mismatch.');
        Assert.areEqual(expectedProject.Start_Date__c, pDto.startDate, 'Project start date mismatch.');
        Assert.areEqual(expectedProject.Estimated_End_Date__c, pDto.endDate, 'Project end date mismatch.');
        Assert.areEqual(expectedProject.Project_Completion_Status__c, pDto.completionPercentage, 'Project completion percentage mismatch.');
        // Verify the newly introduced Project type mapping.
        String expectedProjectType = expectedProject.Type_Of_Project__c;
        if (expectedProjectType == null && expectedProject.Interior_Project_Type__r != null) {
            expectedProjectType = expectedProject.Interior_Project_Type__r.Name;
        }
        Assert.areEqual(expectedProjectType, pDto.projectType, 'Project type mismatch.');
        Assert.areEqual(WEEKLY_UPDATE_LINK, pDto.weeklyUpdateExternalLink, 'Weekly update external link mismatch.');
        Assert.isNotNull(pDto.vendors, 'Vendor list should be initialized.');
    }

    /**
    * @description Verifies all Vendor DTO field mappings.
    * @param expectedVendor Persisted Vendor Assignment record.
    * @param vDto Vendor DTO returned by the service.
    */
    private static void assertVendorDetails(Vendor_Assignment__c expectedVendor, MobileProjectStatusService.VendorDTO vDto) {

        Assert.areEqual('Premium Steel', vDto.vendorName, 'Vendor name mismatch.');
        Assert.areEqual('Server Room Setup', vDto.vendorCategory, 'Vendor category mismatch.');
        Assert.areEqual(75.5, vDto.completionPercentage, 'Vendor completion percentage mismatch.');
        Assert.areEqual(Date.today(), vDto.startDate, 'Vendor work start date mismatch.');
        Assert.areEqual(Date.today().addDays(10), vDto.endDate, 'Vendor work end date mismatch.');
        Assert.areEqual(expectedVendor.Vendor_Tasks_Remaining_Percentage__c, vDto.remainingTasks, 'Vendor remaining tasks percentage mismatch.');
        Assert.areEqual('In-Progress', vDto.status, 'Vendor status mismatch.');
    }

    /**
     * @description Tests the scenario where contactId is missing.
     */
    @IsTest
    static void testGetProjectsMissingContactId() {

        setupRestRequest('{"wrongKey":"noId"}');
        Test.startTest();
        MobileProjectStatusService.ResponseDTO response = MobileProjectStatusService.getProjects();
        Test.stopTest();
        Assert.isFalse(response.success, 'Success should be false for missing Contact Id.');
        Assert.areEqual('Missing Contact Id', response.message, 'Validation message mismatch.');
        Assert.isTrue(response.projects.isEmpty(), 'No Projects should be returned for missing Contact Id.');
    }

    /**
     * @description Tests exception handling using malformed JSON.
     */
    @IsTest
    static void testGetProjectsException() {

        setupRestRequest('{ contactId: "unquoted" ');
        Test.startTest();
        MobileProjectStatusService.ResponseDTO response = MobileProjectStatusService.getProjects();
        Test.stopTest();
        Assert.isFalse(response.success, 'Success should be false when an exception occurs.');
        Assert.isTrue(String.isNotBlank(response.message), 'Exception message should be populated.');
        Assert.isTrue(response.projects.isEmpty(), 'No Projects should be returned for malformed JSON.');
    }

    /**
     * @description Tests retrieval for a Contact without Projects. Verifies that another Contact's Projects are not returned.
     */
    @IsTest
    static void testContactWithoutProjects() {

        Contact otherContact = TestDataUtility.createContact('Other Client', 'no.project@test.com', 'pass123');
        setupRestRequest(
            JSON.serialize(
                new Map<String, String>{
                    'contactId' => String.valueOf(otherContact.Id)
                }
            )
        );
        Test.startTest();
        MobileProjectStatusService.ResponseDTO response = MobileProjectStatusService.getProjects();
        Test.stopTest();
        Assert.isTrue(response.success,'Contact without Projects should return success.');
        Assert.areEqual('Success', response.message, 'Success message mismatch.');
        Assert.isNotNull(response.projects, 'Project list should be initialized.');
        Assert.isTrue(response.projects.isEmpty(), 'Projects belonging to another Contact must not be returned.');
    }
}