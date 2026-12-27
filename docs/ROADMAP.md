# Local MLX roadmap

Next integrations and changes, ordered by what they bring for the effort they take.
Effort: **S** about a day, **M** a few days, **L** more than a week.

Already in the app, so not listed here: App Intents and Shortcuts, Spotlight indexing, the quick-ask
panel, widgets, the share extension, the local API server, export to Markdown, PDF and Word, prompt
variables, summarize, rewrite and translate from other apps, summaries of long chats, iCloud sync,
voice and transcription.

## 1. Do first

| Change | Why | Effort |
| --- | --- | --- |
| Run the catalog servers from inside the sandboxed app, with a chosen folder and a token | Start commands answer outside the sandbox only | S |
| Redraw the inspector less while a reply streams, and release idle API server caches | Left over from the performance audit | S |

## Known limits

- iOS cannot start command-based MCP servers. Only servers already listening on the device
  (127.0.0.1) work there.
- Outbound requests are limited to model discovery, downloads and, when the user turns it on, web
  search. Any new network use should stay opt-in and be named on the Privacy page.
