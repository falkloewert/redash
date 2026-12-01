# Slack incoming webhook: contract the mock follows

Source: Slack API docs, "Sending messages using incoming webhooks"
(https://api.slack.com/messaging/webhooks, sections "Handling errors" and "Escaping text"), read 2026-12-01.
No real webhook was called: the sandbox has no Slack workspace and no credential.

Request (what Redash's `redash/destinations/slack.py` sends):

    POST https://hooks.slack.com/services/T000/B000/XXXX
    content-type: (none set by Redash; body is JSON bytes)
    {"attachments": [{"text": "...", "color": "#c0392b",
                      "fields": [{"title": "Query", "type": "mrkdwn", "value": "..."},
                                 {"title": "Alert", "type": "mrkdwn", "value": "..."},
                                 {"title": "Description", "value": "..."}]}]}

Responses (body is plain text, not JSON):

| Case | Status | Body |
| --- | --- | --- |
| accepted | 200 | `ok` |
| body is not valid JSON | 400 | `invalid_payload` |
| no text and no attachments | 400 | `no_text` |
| unknown or revoked webhook | 404 | `no_service` |
| channel archived | 410 | `channel_is_archived` |

Text rendering: Slack treats only `&`, `<` and `>` as control characters in message text and expects them
as `&amp;`, `&lt;`, `&gt;`; it decodes exactly these three. Any other HTML entity (`&#x27;`, `&quot;`) is shown
to the reader literally. The mock's inspector page renders text the same way.
