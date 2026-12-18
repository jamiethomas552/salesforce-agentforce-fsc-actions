/**
 * Agentforce custom action: open a service request (Case) for a client.
 *
 * The agent collects the request type and a short description from the user,
 * then calls this action. Input is validated here rather than trusting the
 * model: request types are limited to an allow-list and descriptions are
 * length-checked and stripped of obvious account/card numbers before saving.
 */
public with sharing class CreateServiceRequestAction {
    public static final Set<String> ALLOWED_TYPES = new Set<String>{
        'Address Change',
        'Beneficiary Update',
        'Statement Request',
        'Transfer Question',
        'General Inquiry'
    };
    public static final Integer MAX_DESCRIPTION = 2000;

    public class Request {
        @InvocableVariable(label='Client Account Id' description='Salesforce Id of the client.' required=true)
        public Id clientAccountId;

        @InvocableVariable(
            label='Request Type'
            description='One of: Address Change, Beneficiary Update, Statement Request, Transfer Question, General Inquiry.'
            required=true
        )
        public String requestType;

        @InvocableVariable(
            label='Description'
            description='What the client needs, in the user\'s words. Do not include account or card numbers.'
            required=true
        )
        public String description;
    }

    public class Result {
        @InvocableVariable(label='Case Number' description='Number of the created service request.')
        public String caseNumber;

        @InvocableVariable(label='Case Id' description='Salesforce Id of the created service request.')
        public Id caseId;

        @InvocableVariable(label='Error' description='Why the request could not be created, if it failed.')
        public String error;
    }

    @InvocableMethod(
        label='Create Client Service Request'
        description='Creates a service request case for a client after the user confirms the request type and description.'
        category='Financial Services'
    )
    public static List<Result> create(List<Request> requests) {
        List<Result> results = new List<Result>();
        List<Case> toInsert = new List<Case>();
        List<Integer> positions = new List<Integer>();

        for (Integer i = 0; i < requests.size(); i++) {
            Request request = requests[i];
            Result result = new Result();
            results.add(result);

            String problem = validate(request);
            if (problem != null) {
                result.error = problem;
                continue;
            }
            toInsert.add(
                new Case(
                    AccountId = request.clientAccountId,
                    Subject = request.requestType,
                    Description = redact(request.description.trim()),
                    Origin = 'Agent',
                    Priority = 'Medium'
                )
            );
            positions.add(i);
        }

        if (!toInsert.isEmpty()) {
            List<Database.SaveResult> saves = Database.insert(toInsert, false, AccessLevel.USER_MODE);
            Set<Id> created = new Set<Id>();
            for (Database.SaveResult save : saves) {
                if (save.isSuccess()) {
                    created.add(save.getId());
                }
            }
            Map<Id, Case> numbers = new Map<Id, Case>(
                [SELECT Id, CaseNumber FROM Case WHERE Id IN :created WITH USER_MODE]
            );
            for (Integer j = 0; j < saves.size(); j++) {
                Result result = results[positions[j]];
                if (saves[j].isSuccess()) {
                    result.caseId = saves[j].getId();
                    result.caseNumber = numbers.get(saves[j].getId())?.CaseNumber;
                } else {
                    result.error =
                        'The service request could not be saved: ' + saves[j].getErrors()[0].getMessage();
                }
            }
        }
        return results;
    }

    @TestVisible
    private static String validate(Request request) {
        if (request == null || request.clientAccountId == null) {
            return 'A client account Id is required.';
        }
        if (String.isBlank(request.requestType) || !ALLOWED_TYPES.contains(request.requestType)) {
            return 'Request type must be one of: ' + String.join(new List<String>(ALLOWED_TYPES), ', ') + '.';
        }
        if (String.isBlank(request.description)) {
            return 'A description is required.';
        }
        if (request.description.length() > MAX_DESCRIPTION) {
            return 'Description must be ' + MAX_DESCRIPTION + ' characters or fewer.';
        }
        return null;
    }

    /** Masks runs of 8+ digits (account or card numbers), keeping the last 4. */
    @TestVisible
    private static String redact(String text) {
        Pattern digits = Pattern.compile('\\b(\\d[ -]?){4,}(\\d{4})\\b');
        Matcher matcher = digits.matcher(text);
        String output = text;
        while (matcher.find()) {
            String found = matcher.group(0);
            String compact = found.replaceAll('[ -]', '');
            if (compact.length() >= 8) {
                output = output.replace(found, '****' + compact.right(4));
            }
        }
        return output;
    }
}
