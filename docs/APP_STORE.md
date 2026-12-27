# App Store submission

Guideline numbers refer to Apple's App Review Guidelines, read in December 2026. Read them again
before submitting.

## Handled in the app

| Guideline | What the app does |
| --- | --- |
| 2.4.5, 2.5.2 (no downloaded code) | Releases start no command. `npx` and `uvx` servers are compiled out; only loopback servers remain. |
| 2.4.5(i) (sandbox) | The Mac app is sandboxed. |
| 4.2.3(ii) (download size) | The catalog shows a model's size before downloading it. |
| 4.7.5 (age) | Uncensored community models are listed only after the person says they are 18 or older. Off by default. |
| 5.1.2(i) (sharing data) | The first web search with a provider names it and asks for agreement. |
| 1.2, 4.7.1 (reporting) | "Report a Problem" on each reply and in Privacy & About. |

## To do in App Store Connect

1. **Age rating**: answer the questionnaire honestly (2.3.6). Unfiltered models can produce mature
   content, so expect the highest rating.
2. **Privacy policy URL**: publish `website/privacy.html` and give its address (5.1.1(i)).
3. **Support URL and contact**: publish a support page, and name a contact there (1.5).
4. **App privacy answers**: the app collects nothing itself. Web search sends words to the provider
   the person chose; review how Apple's definitions apply before answering.
5. **Export compliance**: confirm the encryption declaration.
6. **Review notes** (2.3.1(a)): describe the local API server on 127.0.0.1 and its
   `network.server` entitlement, the global shortcut, calendar access, MCP loopback servers, web
   search, and the setting for uncensored models.

## Risks

- Apple may still reject the listing of uncensored models. Removing the setting would then keep
  imported models working.
- Guideline 1.2 asks for filtering of objectionable content. The app has no filter of its own: it
  relies on each model's safety training, which uncensored models remove.
- The report button opens a public GitHub issue form and needs a GitHub account. A support email
  address would be easier for most people.
