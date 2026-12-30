# DEMO_SCRIPT.md: Nordvik machine rental demo

About 20 minutes. Story: **Byggpartner Väst AB** needs machines for "Skola Mölndal etapp 2". Nordvik serves them from Depot Göteborg.

## Cast

- Erik Sandberg, site worker at Byggpartner Väst (customer ordering user)
- Anna Lindberg, company admin at Byggpartner Väst
- Johan Berg, counter/sales, Depot Göteborg
- Karim Haddad, driver, Depot Göteborg
- Sara Nilsson, service technician, Depot Göteborg
- Peter Åkesson, branch manager, Depot Göteborg

## Acts

**Act 1: Sign in and organizations (2 min).** Open the portal. The ThunderID sign-in shows the Nordvik logo. Sign in as Erik: the customer portal opens with Byggpartner Väst in the header. Sign out, sign in as Johan: the staff counter view opens. *Shows:* one app, organizations, role-based views, branding.

**Act 2: Customer books with the booking assistant (4 min).** Erik asks: "Jag behöver en minigrävare och en saxlift till Mölndal nästa vecka, måndag till fredag." The assistant checks availability, suggests a Minigrävare 1,8 t and a Saxlift 8 m from Göteborg, shows the price with delivery, and creates a booking **request**. It cannot confirm. Erik reviews and submits. *Shows:* customer agent, MCP tools through the gateway, agent proposes only.

**Act 3: Quote and upsell (3 min).** Johan opens the request. The quote and upsell agent drafts a quote and suggests a tilt bucket, a safety kit and the damage waiver, based on Byggpartner's history. Johan edits the waiver in, and approves sending. The quote email lands in Mailpit. Anna accepts the quote in the customer portal. *Shows:* staff agent, approval card, Mailpit.

**Act 4: Confirm, credit check and contract (2 min).** Johan confirms the booking. The contract is created. If the booking pushed the customer over the credit limit (optional variant with Sjöbris Bygg), confirmation waits for Peter. *Shows:* credit limits, human confirmation.

**Act 5: Logistics (2 min).** The logistics planner proposes tomorrow's routes for 7 jobs and 2 drivers, with time windows. The depot lead edits one stop and dispatches. Karim sees his route on the driver view (mobile layout) and marks the delivery done. *Shows:* planning agent, dispatch approval.

**Act 6: Check-out, return and damage triage (4 min).** Show check-out photos and meter hours for NV-EX-0012, then the check-in after return: bucket edge damage, 30% fuel. The damage triage agent compares check-out and check-in, drafts an assessment (minor damage, repair estimate), proposes a damage charge and fuel charge, and drafts a work order. Peter approves the charge, edits the amount, and the invoice draft gets the lines. Peter issues the invoice. *Shows:* photos, meter hours, damage charges, human approval with edit.

**Act 7: Service and customer view (1 min).** The triage agent lists NV-EX-0007 as overdue for service and drafts a work order in a free slot. Anna sees the invoice by project and cost centre in the customer portal. *Shows:* maintenance, customer cost control.

**Act 8: Observe and prove the agent ID (2 min).** In the Agent Manager console, open traces for each agent: LLM calls, tool calls, guardrail events. Show that the trace tag equals the agent's ThunderID `client_id`, and that `audit_log` rows join on the same ID and trace ID. Show a denied attempt: an agent token calling a confirm endpoint gets 403. *Shows:* governance and accountability.

## Short version (8 minutes)

Acts 1, 2, 3, 6 and 8.

## Presenter fallbacks

- LLM slow or unavailable: use the seeded draft quotes, routes and assessments; approvals still work.
- Agent Manager traces missing: show `audit_log` filtered by agent `client_id`.
- Path E agents: same demo, agents run as Deployments in `rental-agents`.
