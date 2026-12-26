# Local MLX roadmap

Next integrations and changes, ordered by what they bring for the effort they take.
Effort: **S** about a day, **M** a few days, **L** more than a week.

Already in the app, so not listed here: App Intents and Shortcuts, Spotlight indexing, the quick-ask
panel, widgets, the share extension, the local API server, Markdown export, iCloud sync, voice and
transcription.

## 1. Do first

| Change | Why | Effort |
| --- | --- | --- |
| Let the user choose the folder that file, Git and Excel servers work in (security-scoped bookmark) | Today they only see the app's own Documents folder, which limits them a lot | M |
| Environment variables and tokens for MCP servers, secrets kept in the Keychain | Needed for GitHub, Brave Search, Notion and most servers with an account | M |
| Run every catalog server once on a real Mac and remove or fix those that fail | Start commands were checked against package documentation only; browser automation may not run inside the sandbox | S |
| Show a server's error output when its test fails | "Not answering" does not say why | S |
| Summarize old turns when a chat gets close to the context window | Long chats stay usable instead of losing their beginning | M |

## 2. Productivity

| Change | Why | Effort |
| --- | --- | --- |
| Projects with their own instructions, documents and skills (a project is only a name today) | One click sets up the context for a recurring job | L |
| Semantic document search with on-device embeddings, combined with the current word search | Finds passages that use other words than the question | M |
| macOS Services menu and iOS share sheet actions: summarize, rewrite, translate the selection | Use the model without opening the app | M |
| Variables in saved prompts (`{selection}`, `{clipboard}`, `{date}`) | Turns a prompt into a reusable tool | S |
| Export a reply or a chat to PDF and DOCX | Results leave the app ready to send | M |

## 3. Web

| Change | Why | Effort |
| --- | --- | --- |
| Optional search provider with the user's own key, or a SearXNG address | The free search page can refuse automated requests; a provider is steadier | M |
| Let the model decide to search when the question needs it | No need to remember the globe button | M |
| Show which pages were read and which only gave a snippet | Makes citations easier to trust | S |

## 4. Performance

Found by reading the code; none of it has been measured yet. Profile with Instruments first.

| Change | Why | Effort |
| --- | --- | --- |
| Parse Markdown incrementally while a long reply streams | The whole reply is parsed again about every 80 characters | M |
| Keep only chat summaries in memory and load a transcript when it opens | Every transcript of the recent list stays in memory | M |
| Keep the history search index on disk | The first search after a launch reads every file | S |

## Known limits

- iOS cannot start command-based MCP servers. Only servers already listening on the device
  (127.0.0.1) work there.
- Outbound requests are limited to model discovery, downloads and, when the user turns it on, web
  search. Any new network use should stay opt-in and be named on the Privacy page.
