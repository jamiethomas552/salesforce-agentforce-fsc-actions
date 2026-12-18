/**
 * Requires an org with the Financial Services Cloud managed package (FinServ).
 * All data is synthetic.
 */
@IsTest
private class FscAgentActionsTest {
    @TestSetup
    static void makeData() {
        Account client = new Account(Name = 'Synthetic Household');
        insert client;

        insert new List<FinServ__FinancialAccount__c>{
            new FinServ__FinancialAccount__c(
                Name = 'Checking (synthetic)',
                FinServ__PrimaryOwner__c = client.Id,
                FinServ__FinancialAccountType__c = 'Checking',
                FinServ__Balance__c = 12000,
                FinServ__Status__c = 'Open'
            ),
            new FinServ__FinancialAccount__c(
                Name = 'Brokerage (synthetic)',
                FinServ__PrimaryOwner__c = client.Id,
                FinServ__FinancialAccountType__c = 'Brokerage',
                FinServ__Balance__c = 88000,
                FinServ__Status__c = 'Open'
            ),
            new FinServ__FinancialAccount__c(
                Name = 'Old Savings (synthetic)',
                FinServ__PrimaryOwner__c = client.Id,
                FinServ__FinancialAccountType__c = 'Savings',
                FinServ__Balance__c = 500,
                FinServ__Status__c = 'Closed'
            )
        };

        insert new List<FinServ__FinancialGoal__c>{
            new FinServ__FinancialGoal__c(
                Name = 'Retirement',
                FinServ__PrimaryOwner__c = client.Id,
                FinServ__TargetValue__c = 1000000,
                FinServ__ActualValue__c = 250000,
                FinServ__TargetDate__c = Date.newInstance(2045, 1, 1),
                FinServ__Status__c = 'In Progress'
            ),
            new FinServ__FinancialGoal__c(
                Name = 'Emergency fund',
                FinServ__PrimaryOwner__c = client.Id,
                FinServ__TargetValue__c = 20000,
                FinServ__ActualValue__c = 15000,
                FinServ__Status__c = 'In Progress'
            )
        };
    }

    private static Id clientId() {
        return [SELECT Id FROM Account WHERE Name = 'Synthetic Household'].Id;
    }

    @IsTest
    static void summaryTotalsOpenAccountsAndGoals() {
        ClientFinancialSummaryAction.Request request = new ClientFinancialSummaryAction.Request();
        request.clientAccountId = clientId();

        ClientFinancialSummaryAction.Result result = ClientFinancialSummaryAction.summarise(
            new List<ClientFinancialSummaryAction.Request>{ request }
        )[0];

        Assert.isNull(result.error);
        Assert.areEqual(100000, result.totalBalance, 'Closed account is excluded');
        Assert.areEqual(2, result.openAccountCount);
        Assert.areEqual(1, result.goalsBehindPlan, 'Retirement is at 25 percent');
        Assert.isTrue(result.summary.contains('Brokerage: $88,000'), result.summary);
        Assert.isTrue(result.summary.contains('Emergency fund: 75%'), result.summary);
    }

    @IsTest
    static void summaryHandlesClientWithNoData() {
        Account empty = new Account(Name = 'Empty Client');
        insert empty;
        ClientFinancialSummaryAction.Request request = new ClientFinancialSummaryAction.Request();
        request.clientAccountId = empty.Id;

        ClientFinancialSummaryAction.Result result = ClientFinancialSummaryAction.summarise(
            new List<ClientFinancialSummaryAction.Request>{ request }
        )[0];

        Assert.areEqual(0, result.openAccountCount);
        Assert.isTrue(result.summary.contains('No open financial accounts.'));
        Assert.isTrue(result.summary.contains('No active financial goals.'));
    }

    @IsTest
    static void summaryRejectsMissingId() {
        ClientFinancialSummaryAction.Result result = ClientFinancialSummaryAction.summarise(
            new List<ClientFinancialSummaryAction.Request>{ new ClientFinancialSummaryAction.Request() }
        )[0];
        Assert.isNotNull(result.error);
    }

    @IsTest
    static void progressIsBounded() {
        Assert.areEqual(0, ClientFinancialSummaryAction.progressPercent(100, 0));
        Assert.areEqual(100, ClientFinancialSummaryAction.progressPercent(300, 100));
        Assert.areEqual(50, ClientFinancialSummaryAction.progressPercent(50, 100));
    }

    @IsTest
    static void createsServiceRequestAndRedactsNumbers() {
        CreateServiceRequestAction.Request request = new CreateServiceRequestAction.Request();
        request.clientAccountId = clientId();
        request.requestType = 'Statement Request';
        request.description = 'Please resend the March statement for account 1234567890123.';

        CreateServiceRequestAction.Result result = CreateServiceRequestAction.create(
            new List<CreateServiceRequestAction.Request>{ request }
        )[0];

        Assert.isNull(result.error, result.error);
        Assert.isNotNull(result.caseNumber);
        Case saved = [SELECT Subject, Description, Origin FROM Case WHERE Id = :result.caseId];
        Assert.areEqual('Statement Request', saved.Subject);
        Assert.isFalse(saved.Description.contains('1234567890123'), 'Account number must be masked');
        Assert.isTrue(saved.Description.contains('****0123'));
    }

    @IsTest
    static void rejectsUnknownRequestType() {
        CreateServiceRequestAction.Request request = new CreateServiceRequestAction.Request();
        request.clientAccountId = clientId();
        request.requestType = 'Wire $50,000 now';
        request.description = 'Agent-supplied text';

        CreateServiceRequestAction.Result result = CreateServiceRequestAction.create(
            new List<CreateServiceRequestAction.Request>{ request }
        )[0];

        Assert.isNotNull(result.error);
        Assert.areEqual(0, [SELECT COUNT() FROM Case]);
    }

    @IsTest
    static void mixedBatchKeepsResultsAligned() {
        CreateServiceRequestAction.Request good = new CreateServiceRequestAction.Request();
        good.clientAccountId = clientId();
        good.requestType = 'Address Change';
        good.description = 'Client moved to Atlanta.';
        CreateServiceRequestAction.Request bad = new CreateServiceRequestAction.Request();
        bad.clientAccountId = clientId();
        bad.requestType = 'Address Change';
        bad.description = ' ';

        List<CreateServiceRequestAction.Result> results = CreateServiceRequestAction.create(
            new List<CreateServiceRequestAction.Request>{ bad, good }
        );

        Assert.isNotNull(results[0].error);
        Assert.isNotNull(results[1].caseId);
    }
}
