# Backend building blocks — not a deployed service

`image_provider.py` implements one server-side OpenAI image edit request. It validates basic input size/type, constructs difficulty-specific outline instructions, returns PNG bytes, and avoids automatically retrying a potentially billable request. It has only been tested with mocked responses. No live API call has been made.

Configure `OPENAI_API_KEY` and `OPENAI_IMAGE_MODEL` in the eventual server's secret configuration. Do not put the API key in Swift, an app bundle, a repository, a chat message, or a client-side setting. Model selection remains explicit so deployment must choose a currently available model after cost/quality evaluation. A ChatGPT account is not currently connected to this adapter.

API contract consulted: [OpenAI image editing API](https://developers.openai.com/api/reference/resources/images/methods/edit). Validate the chosen model's accepted options during deployment.

`credits.py` implements SQLite grants and reservations with transactions. Use trusted server-side grant IDs derived from verified Apple transaction IDs or a verified subscription's renewal-week ID. Granting the same ID twice does not double-credit. Reservations consume expiring credits first, prevent concurrent overspending, and use one job ID per conversion. Repeating a reservation must not start another provider request. Failed jobs refund only unexpired grants; an expired week's balance cannot reappear in a new week.

Still needed to expose this to the app:

- Authenticated HTTPS API, user identity, upload consent and retention policy.
- Real image decoding/normalization on ingress, request limits, rate limits and cost budgets.
- Verified App Store transactions and subscription status; transaction notification handling and weekly scheduling. Never trust an entitlement or credit grant supplied directly by a client.
- Durable conversion job queue, output persistence and recovery for jobs reserved before a process crash. A provider timeout may have incurred a charge; do not blindly retry it.
- Integration of AI outlines with closed-region detection, source-aligned color assignment and preview acceptance. Do not reuse the template's arbitrary palette assignment for photo-derived AI pages.
- Monitoring, secret management and production database deployment.

No HTTP listener, public endpoint, payment flow, account creation or deployment was performed. The module is intentionally not presented as a finished production backend.
