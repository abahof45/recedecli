# Recede CLI

**Your coding agent. Not your bill.**

Recede CLI is a terminal-based agentic coding assistant built around free-model access. It can work through a coding task in steps—inspect your project, edit files, run commands, review errors, and iterate—while keeping you in control.

> **Model availability note:** Recede CLI is intended for free models from free-model providers only. It does not support paid model offerings. Free endpoints may have usage caps, throttling, availability changes, or provider-specific conditions.

## What it does

- **Agentic coding loop:** inspect project context, make changes, execute commands, and iterate toward the task.
- **Bring your own key (BYOK):** use your own API key for supported free-model providers.
- **Compatible endpoints:** configure an OpenAI-compatible endpoint that offers free models.
- **Provider choice:** connect to supported free-model services rather than being locked to one model host.
- **Model racing (when configured):** send a task to multiple eligible providers/models and compare or select responses. This can consume quota at each provider involved.
- **Human-in-the-loop safety:** command approval is designed to keep execution under your control; automatic approval is an opt-in workflow, not the default.
- **Terminal-native workflow:** use it from your shell alongside your existing project and tools.

## How it works

1. **Configure a free-model provider.** Choose a supported provider and enter your own API key, or set up a compatible endpoint with free model access.
2. **Choose an available free model.** Provider model lists and free-tier availability can change; verify what your provider currently offers.
3. **Give Recede CLI a coding task.** It uses the model to plan and request actions in the project.
4. **Review and approve actions.** Depending on your configuration, Recede CLI asks before executing shell commands. Keep approval enabled unless you intentionally want an automated workflow.
5. **Let it iterate.** It can inspect command output/errors and continue with additional edits or commands until the task is complete or it needs your input.

## Providers and endpoints

Recede CLI has been described as integrating with providers such as OpenRouter, ApiNex, Requesty, NVIDIA NIM, Groq, Z.ai, and the Recede API, plus configurable OpenAI-compatible endpoints and an all-at-once/racing mode.

**Important:** provider catalogs, free model IDs, API compatibility, and free quotas can change. Check the provider's current dashboard and the Recede CLI setup menu for what is currently available. Only use endpoints/models offered without charge; paid models are outside Recede CLI's supported scope.

## Installation and first run

Use the installer distributed with the project's official release/repository. Once installed, the general flow is:

```sh
recede --setup
recede
```

If you downloaded an installer script, follow its instructions and inspect it before running it. Exact installation commands and supported operating systems should be documented in the project's release assets.

## Safety

- Review shell commands before approving them.
- Automatic approval (if available) should be enabled only when you understand the risks and are working in a trusted project.
- Avoid exposing secrets, tokens, `.env` files, or private keys in prompts or logs.
- A model can make mistakes; inspect diffs and test your code before relying on changes.
- Provider API keys and usage are governed by each provider's terms, limits, and security practices.

## FAQ

### Is Recede CLI paid?
The CLI is intended to use free models only. This does not mean unlimited inference: free providers may impose quotas, rate limits, or temporary restrictions.

### Do I need an API key?
Usually, yes, for BYOK providers. You supply your own key for a supported free-model provider or compatible endpoint.

### Can I use paid models?
No. Recede CLI is scoped to free-model providers and free model offerings.

### Does BYOK mean the model is hosted locally?
No. BYOK means you supply the provider credential. The model generally runs on the provider's infrastructure unless you configure an endpoint that you operate.

### Does racing use more quota?
It can. If a task is sent to multiple providers/models, each provider may count that request against its own limits.

### Is it fully autonomous?
It can perform iterative agentic work, but safety approvals and human review remain important. Treat generated code and shell actions as untrusted until checked.

## Contributing

Issues, bug reports, provider compatibility notes, and improvements to documentation are welcome. Please include your operating system, Recede CLI version, provider/endpoint type, model identifier, and a redacted error log when reporting a problem. Never include API keys or secrets.

## License

Add the project's actual license here and include its license file before publishing. Do not assume a license.

## Project links

Replace these placeholders with the official repository, releases, issue tracker, and website URLs:

- Repository: `YOUR_REPOSITORY_URL`
- Releases: `YOUR_RELEASES_URL`
- Website: `YOUR_GITHUB_PAGES_URL`
