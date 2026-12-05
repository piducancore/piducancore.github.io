---
date: 2026-12-04
description: Installing the missing ZeroClaw dashboard and building a Hello World app that runs on the Cardputer Zero’s built-in display.
draft: false
---

# From preinstalled ZeroClaw to a working Hello World app on the Cardputer Zero

My Cardputer Zero arrived with ZClaw preinstalled. I could interact with the assistant on the device, but the web dashboard was missing.

What followed was a practical experiment: install the dashboard, configure the assistant, and ask it to create an application that I could launch directly from the Cardputer’s menu.

The result was simple and satisfying: a new **Hello World** entry in APPLaunch that displayed **HELLO WORLD in big white letters on the built-in LCD**.

Getting there exposed several distinctions that weren’t obvious at first: installing a dashboard versus replacing the backend, granting permissions versus enabling tools, and generating an application versus proving it actually runs.

## Installing the missing dashboard

ZClaw is the device’s chat application; ZeroClaw provides the backend. On my device, the backend was already running as a user systemd service.

Checking its version over SSH showed:

```text
zeroclaw 0.8.2
```

The gateway was listening on `127.0.0.1:42617`. Requesting its root page returned HTTP 503 with a message saying the web dashboard was unavailable.

The backend worked. Its frontend assets were missing.

We cloned the [ZeroClaw repository](https://github.com/zeroclaw-labs/zeroclaw) onto my Mac and checked out **v0.8.2**, matching the installed backend. Using the latest development frontend would have introduced an unnecessary compatibility risk.

The build required Node.js 24. We installed the frontend dependencies, obtained the OpenAPI schema from the running device’s `/api/openapi.json` endpoint, and generated the TypeScript API definitions from that schema. The production build then completed successfully.

Only the resulting dashboard assets needed to go onto the Cardputer:

```text
~/.local/share/zeroclaw/web/dist/
```

After copying them with SCP, we restarted the existing service:

```sh
systemctl --user restart zeroclaw
```

We didn’t rebuild or replace the backend.

To access the dashboard from my Mac, we opened an SSH tunnel. Using placeholders for your own SSH username and device address:

```sh
ssh -N -L 42618:127.0.0.1:42617 USER@DEVICE_IP
```

The dashboard was then available at:

```text
http://127.0.0.1:42618/
```

We verified that the HTML, JavaScript, and CSS returned HTTP 200. I opened it in my browser and continued configuration there.

## Giving the assistant the capabilities it needed

My first assumption was that disabling **Workspace Only** would give ZeroClaw control over the device. That turned out to be only one part of the configuration.

ZeroClaw separates several concerns:

| Control | What it governs |
|---|---|
| Risk profile | Approvals, command restrictions, filesystem boundaries, and sandbox settings |
| Allowed Tools | Which tools the model can actually call |
| Runtime profile | Execution settings and action budgets |
| Linux permissions | What the service’s operating-system user can modify |

For this experiment, I configured a permissive risk profile: full autonomy, workspace restrictions disabled, unrestricted commands, and the relevant approval and sandbox restrictions disabled.

Those are broad permissions. They reflect this experiment on my own device, rather than a requirement for merely installing the dashboard.

Even then, web research didn’t work immediately. Inspection revealed that the profile allowed only four tools:

```text
shell
file_read
file_write
file_edit
```

Full autonomy hadn’t enabled web search. The tool list needed to include `web_search_tool` and `web_fetch`, or be cleared to remove that particular allowlist restriction.

Once web requests were attempted, some still failed because Reddit returned HTTP 403 and the search provider rejected requests. Those were external access failures, not filesystem-permission problems. The useful response was to continue with local inspection and official documentation.

## Fixing a model/API mismatch

After switching to `gpt-6-luna`, I encountered another configuration problem. The API rejected function tools combined with the configured reasoning effort through `/v1/chat/completions`.

The error specifically recommended the Responses API.

ZeroClaw 0.8.2 supports this through the OpenAI provider’s **Wire API** setting. Switching it to `responses` addressed that endpoint mismatch while retaining reasoning and tools.

This was a provider setting, separate from the agent’s permissions.

## Understanding the limits

Two different limits repeatedly interrupted the work:

- **Max Tool Iterations** limited how long one response could continue its tool-calling loop.
- **Max Actions Per Hour** limited actions across responses.

Increasing one didn’t remove the other.

During troubleshooting, I eventually set the iteration limit to `4294967295`. The script was saved afterward, but that sequence does **not** establish that billions—or even thousands—of iterations were necessary.

The final configuration inspection showed an hourly action limit of **1,000** and an iteration limit of **4,294,967,295**. The retained runtime trace covered only part of the session, so we couldn’t reconstruct every earlier limit failure.

That extreme iteration setting is an account of what happened, not a recommended default. The important lesson is to inspect the active settings and distinguish the two limits before increasing either.

## Creating an app for the actual device

The first application attempt used Zenity and created a desktop entry under:

```text
~/.local/share/applications/
```

That wasn’t enough to demonstrate a working Cardputer application.

We hadn’t established that APPLaunch scanned that directory. We also hadn’t established that a Zenity window would appear on the device’s LCD.

Inspection identified the launcher’s installed application directory:

```text
/usr/share/APPLaunch/applications/
```

The built-in LCD was exposed through:

```text
/dev/fb_lcd
```

with `fb0` identified as `panel-mipi-dbid`.

The implementation changed accordingly. Instead of relying on a desktop dialog, ZeroClaw generated a small C program that writes directly to the framebuffer.

The program:

- Opens `/dev/fb_lcd`, falling back to `/dev/fb0`.
- Reads the framebuffer’s dimensions and pixel layout.
- Maps its memory.
- Paints a dark blue background.
- Draws “HELLO WORLD” using small bitmap glyphs enlarged into white characters.
- Waits eight seconds before exiting.

It is a minimal framebuffer demonstration. It doesn’t implement keyboard navigation or explicitly restore the previous screen.

## Installing the application

ZeroClaw packaged the C source and launcher entry into a shell installer. The script compiles the program on the Cardputer using:

```sh
cc -O2 -Wall -Wextra
```

It installs the executable at:

```text
/usr/local/bin/hello-world-fb
```

and creates:

```text
/usr/share/APPLaunch/applications/hello-world.desktop
```

The launcher entry is straightforward:

```ini
[Desktop Entry]
Type=Application
Name=Hello World
Comment=Framebuffer Hello World test
Exec=/usr/local/bin/hello-world-fb
Terminal=false
```

Writing into those system directories required `sudo`. Full autonomy hadn’t changed the Linux user’s privileges, so I ran the installer myself over SSH and entered my password in the terminal.

The installer didn’t reboot the device or restart APPLaunch.

The working installer is included with this article: [install-hello-world-applaunch.sh](article-assets/install-hello-world-applaunch.sh).

## The successful run

The new **Hello World** entry appeared in the launcher.

I selected it.

The LCD displayed **HELLO WORLD in big white letters**.

That physical test established what the earlier generated files had not: APPLaunch discovered the entry, launched the executable, and the program successfully drew on the built-in screen.

The project was small, but the path to it was useful. A preinstalled assistant became much easier to configure through its web dashboard, and it ultimately produced a working application for the device it was running on. Getting there required checking real configuration, separating permissions from capabilities, and testing the result on the hardware.

The most satisfying moment wasn’t when the assistant said it had created an app. It was when I selected the new launcher entry and saw the words on the screen.
