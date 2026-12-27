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
| Publish on the App Store | See [APP_STORE.md](APP_STORE.md) | M |

## Known limits

- The app starts no MCP command server (App Store rules 2.4.5 and 2.5.2). Only servers already
  listening on the device (127.0.0.1) work.
- Outbound requests are limited to model discovery, downloads and, when the user turns it on, web
  search. Any new network use should stay opt-in and be named on the Privacy page.
