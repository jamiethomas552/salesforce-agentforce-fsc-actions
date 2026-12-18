# Agent design

How the two Apex actions are wired into an Agentforce agent in Agent Builder. Names and wording are examples for a demo org.

## Agent

- **Type:** internal employee agent for bankers and advisors (not customer-facing).
- **Runs as:** the signed-in user, so record access follows their sharing and permission sets.

## Topic 1: Client Financial Overview

**Classification description**
Questions about a client's or household's accounts, balances, holdings, or progress toward financial goals.

**Scope**
Summarise what the client holds with the institution and how they are tracking against goals. Do not give investment advice or predict returns.

**Instructions**
1. If the user has not identified a client and is not on a client record, ask which client they mean.
2. Call **Get Client Financial Summary** with the client's Account Id.
3. Answer using only the values in the action's Summary output. Do not calculate or estimate other numbers.
4. If the action returns an Error, tell the user plainly and do not retry with a different client.
5. If Goals Behind Plan is greater than zero, mention which goals are behind and suggest the advisor review them with the client.

**Actions:** Get Client Financial Summary

## Topic 2: Client Service Requests

**Classification description**
Requests to open a service request for a client: address change, beneficiary update, statement request, transfer question, general inquiry.

**Instructions**
1. Confirm the client, the request type (from the allowed list) and a one- or two-sentence description.
2. Never include full account or card numbers in the description.
3. Read the request back to the user and ask for confirmation before calling **Create Client Service Request**.
4. After success, give the user the Case Number. On error, show the error message.

**Actions:** Create Client Service Request

## Example conversation (synthetic)

> **User:** How is the Synthetic Household doing against their goals?
>
> **Agent:** They have 2 open accounts totalling $100,000 (Brokerage $88,000, Checking $12,000). Emergency fund is at 75% of $20,000. Retirement is at 25% of $1,000,000 by 1/1/2045, which is behind plan, so it may be worth reviewing at the next meeting.
>
> **User:** Open a statement request for their March statement.
>
> **Agent:** I'll create a Statement Request for Synthetic Household: "Resend the March statement." Shall I go ahead?
>
> **User:** Yes.
>
> **Agent:** Done. Case 00001027 has been created.
