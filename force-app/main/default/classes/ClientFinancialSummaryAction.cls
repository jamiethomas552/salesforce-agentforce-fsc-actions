/**
 * Agentforce custom action: summarise a client's financial accounts and goals.
 *
 * Built for a banker/advisor-facing agent on Financial Services Cloud
 * (FinServ managed package data model). The agent calls this action when a
 * user asks questions such as "What does this household hold with us?" or
 * "How is the client tracking against their goals?".
 *
 * Design notes:
 * - Runs in user mode, so the agent can only read what the signed-in user
 *   can read (FSC compliant data sharing still applies).
 * - Returns a short, pre-formatted summary plus structured values. The agent
 *   grounds its answer in this output instead of querying data itself.
 * - Never returns account numbers or other identifiers the agent does not need.
 */
public with sharing class ClientFinancialSummaryAction {
    public class Request {
        @InvocableVariable(
            label='Client Account Id'
            description='Salesforce Id of the client (person account or household account) to summarise.'
            required=true
        )
        public Id clientAccountId;
    }

    public class Result {
        @InvocableVariable(
            label='Summary'
            description='Plain-language summary of balances by account type and goal progress. Use this to answer the user.'
        )
        public String summary;

        @InvocableVariable(label='Total Balance' description='Sum of balances on open financial accounts.')
        public Decimal totalBalance;

        @InvocableVariable(label='Open Account Count' description='Number of open financial accounts.')
        public Integer openAccountCount;

        @InvocableVariable(
            label='Goals Behind Plan'
            description='Number of active goals whose progress is below 50 percent of target.'
        )
        public Integer goalsBehindPlan;

        @InvocableVariable(label='Error' description='Populated when the summary could not be produced.')
        public String error;
    }

    @InvocableMethod(
        label='Get Client Financial Summary'
        description='Returns open financial account balances grouped by type and progress on active financial goals for one client. Use when the user asks about a client\'s holdings, balances, or goals.'
        category='Financial Services'
    )
    public static List<Result> summarise(List<Request> requests) {
        Set<Id> clientIds = new Set<Id>();
        for (Request request : requests) {
            if (request != null && request.clientAccountId != null) {
                clientIds.add(request.clientAccountId);
            }
        }

        Map<Id, List<FinServ__FinancialAccount__c>> accountsByClient = new Map<Id, List<FinServ__FinancialAccount__c>>();
        Map<Id, List<FinServ__FinancialGoal__c>> goalsByClient = new Map<Id, List<FinServ__FinancialGoal__c>>();
        String queryError;

        try {
            for (FinServ__FinancialAccount__c account : [
                SELECT FinServ__PrimaryOwner__c, FinServ__FinancialAccountType__c, FinServ__Balance__c
                FROM FinServ__FinancialAccount__c
                WHERE FinServ__PrimaryOwner__c IN :clientIds AND FinServ__Status__c != 'Closed'
                WITH USER_MODE
            ]) {
                if (!accountsByClient.containsKey(account.FinServ__PrimaryOwner__c)) {
                    accountsByClient.put(
                        account.FinServ__PrimaryOwner__c,
                        new List<FinServ__FinancialAccount__c>()
                    );
                }
                accountsByClient.get(account.FinServ__PrimaryOwner__c).add(account);
            }
            for (FinServ__FinancialGoal__c goal : [
                SELECT
                    FinServ__PrimaryOwner__c,
                    Name,
                    FinServ__TargetValue__c,
                    FinServ__ActualValue__c,
                    FinServ__TargetDate__c
                FROM FinServ__FinancialGoal__c
                WHERE FinServ__PrimaryOwner__c IN :clientIds AND FinServ__Status__c != 'Completed'
                WITH USER_MODE
                ORDER BY FinServ__TargetDate__c ASC NULLS LAST
            ]) {
                if (!goalsByClient.containsKey(goal.FinServ__PrimaryOwner__c)) {
                    goalsByClient.put(goal.FinServ__PrimaryOwner__c, new List<FinServ__FinancialGoal__c>());
                }
                goalsByClient.get(goal.FinServ__PrimaryOwner__c).add(goal);
            }
        } catch (QueryException e) {
            queryError = 'You do not have access to this client\'s financial data.';
        }

        List<Result> results = new List<Result>();
        for (Request request : requests) {
            Result result = new Result();
            if (request == null || request.clientAccountId == null) {
                result.error = 'A client account Id is required.';
            } else if (queryError != null) {
                result.error = queryError;
            } else {
                List<FinServ__FinancialAccount__c> accounts = accountsByClient.containsKey(
                        request.clientAccountId
                    )
                    ? accountsByClient.get(request.clientAccountId)
                    : new List<FinServ__FinancialAccount__c>();
                List<FinServ__FinancialGoal__c> goals = goalsByClient.containsKey(request.clientAccountId)
                    ? goalsByClient.get(request.clientAccountId)
                    : new List<FinServ__FinancialGoal__c>();
                build(result, accounts, goals);
            }
            results.add(result);
        }
        return results;
    }

    @TestVisible
    private static void build(
        Result result,
        List<FinServ__FinancialAccount__c> accounts,
        List<FinServ__FinancialGoal__c> goals
    ) {
        Map<String, Decimal> balanceByType = new Map<String, Decimal>();
        Decimal total = 0;
        for (FinServ__FinancialAccount__c account : accounts) {
            String type = String.isBlank(account.FinServ__FinancialAccountType__c)
                ? 'Other'
                : account.FinServ__FinancialAccountType__c;
            Decimal balance = account.FinServ__Balance__c == null ? 0 : account.FinServ__Balance__c;
            balanceByType.put(
                type,
                (balanceByType.containsKey(type) ? balanceByType.get(type) : 0) + balance
            );
            total += balance;
        }

        List<String> lines = new List<String>();
        if (accounts.isEmpty()) {
            lines.add('No open financial accounts.');
        } else {
            lines.add(accounts.size() + ' open financial account(s), total balance ' + money(total) + '.');
            List<String> types = new List<String>(balanceByType.keySet());
            types.sort();
            for (String type : types) {
                lines.add('- ' + type + ': ' + money(balanceByType.get(type)));
            }
        }

        Integer behind = 0;
        if (goals.isEmpty()) {
            lines.add('No active financial goals.');
        } else {
            lines.add('Active goals:');
            for (FinServ__FinancialGoal__c goal : goals) {
                Decimal progress = progressPercent(
                    goal.FinServ__ActualValue__c,
                    goal.FinServ__TargetValue__c
                );
                if (progress < 50) {
                    behind++;
                }
                lines.add(
                    '- ' +
                        goal.Name +
                        ': ' +
                        progress.setScale(0) +
                        '% of ' +
                        money(goal.FinServ__TargetValue__c) +
                        (goal.FinServ__TargetDate__c == null
                            ? ''
                            : ' by ' + goal.FinServ__TargetDate__c.format())
                );
            }
        }

        result.summary = String.join(lines, '\n');
        result.totalBalance = total;
        result.openAccountCount = accounts.size();
        result.goalsBehindPlan = behind;
    }

    @TestVisible
    private static Decimal progressPercent(Decimal actual, Decimal target) {
        if (target == null || target <= 0) {
            return 0;
        }
        Decimal value = (actual == null ? 0 : actual) / target * 100;
        return Math.min(100, Math.max(0, value));
    }

    private static String money(Decimal amount) {
        Decimal value = amount == null ? 0 : amount.setScale(0);
        return '$' + value.format();
    }
}
