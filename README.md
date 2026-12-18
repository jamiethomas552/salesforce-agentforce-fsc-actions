# Agentforce Actions for Financial Services Cloud

Apex custom actions for an Agentforce agent that helps bankers and advisors on **Financial Services Cloud**: summarise a client's financial accounts and goals, and open a service request safely.

> **Portfolio project.** Written from scratch to show how I design Agentforce actions for regulated financial-services data. It contains no employer or client code, prompts, configuration, or data. All sample data is synthetic.

## Business problem

Advisors and service reps spend time clicking through Financial Accounts, Goals and Cases to answer simple client questions. An Agentforce agent can answer these in one turn, but only if its actions:

- return **just enough** data, already summarised, so the model does not improvise numbers;
- enforce the **signed-in user's access** (FSC compliant data sharing still applies);
- **validate** anything the model passes in before writing data.

## Actions

| Action (Agent Builder label) | Apex class | What it does |
| --- | --- | --- |
| Get Client Financial Summary | `ClientFinancialSummaryAction` | Totals open financial account balances by type and reports progress on active goals. Returns a plain-language summary plus structured values (total balance, open account count, goals behind plan). |
| Create Client Service Request | `CreateServiceRequestAction` | Creates a Case for the client after the user confirms. Request type must be on an allow-list; description is length-checked and account/card numbers are masked to the last 4 digits. |

Both are `@InvocableMethod`s with `@InvocableVariable` labels and descriptions written for the agent's planner. See [docs/agent-design.md](docs/agent-design.md) for the topic, instructions and action wiring.

## Architecture

```mermaid
flowchart LR
    U[Banker / advisor] --> A[Agentforce agent]
    A -->|topic: Client Financial Overview| S[ClientFinancialSummaryAction]
    A -->|topic: Client Service Requests| C[CreateServiceRequestAction]
    S -->|USER_MODE| FA[(FinServ__FinancialAccount__c)]
    S -->|USER_MODE| FG[(FinServ__FinancialGoal__c)]
    C -->|validate, redact, USER_MODE insert| CS[(Case)]
```

## Tech stack

Agentforce (Agent Builder topics and custom actions) · Invocable Apex · Financial Services Cloud data model (FinServ) · Salesforce DX · GitHub Actions

## Requirements

An org with **Financial Services Cloud** (FinServ managed package data model) and Agentforce enabled, for example a Financial Services Cloud developer/trial org. The code references `FinServ__FinancialAccount__c` and `FinServ__FinancialGoal__c`, so it will not deploy to an org without FSC.

## Setup

```bash
git clone https://github.com/jamiethomas552/salesforce-agentforce-fsc-actions.git
cd salesforce-agentforce-fsc-actions
npm install
sf org login web --alias fsc        # your FSC-enabled org
sf project deploy start --target-org fsc
sf apex run test --target-org fsc --class-names FscAgentActionsTest --result-format human --wait 10
```

Then in **Agent Builder**: add the two Apex actions to the topics described in `docs/agent-design.md`.

## Tests

`FscAgentActionsTest` (synthetic data) covers: totals exclude closed accounts, grouping by type, goal progress and "behind plan" count, client with no data, missing input, progress bounds, Case creation with number masking, rejection of an unknown request type, and correct result alignment in a mixed batch.

## Security and responsible-AI considerations

- **User mode everywhere**: the agent can only see and create what the signed-in user can.
- **Allow-listed writes**: the model cannot invent a request type; free text is masked before it is stored.
- **Minimal output**: no account numbers or unnecessary identifiers are returned to the model.
- **Grounded answers**: the summary is computed in Apex, so the agent quotes numbers instead of calculating them.
- The agent instructions require user confirmation before creating a request.

## Limitations and next steps

- Add a Prompt Builder template that turns the summary into a meeting-prep brief.
- Ground answers in household-level data (Actionable Relationship Center) and Data Cloud for unstructured documents.
- Add agent test cases with the Agentforce Testing Center.

## License

MIT, see [LICENSE](LICENSE).
