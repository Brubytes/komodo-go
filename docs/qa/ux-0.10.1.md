# Komodo Go mobile UX review

2026-12-27 · 0.10.1+16 · 9058ddb · iPhone 18 Pro simulator, iOS 27.2 · Portrait, default text size, light and dark appearances

**Start with the path from an alert to a diagnosis.** The dashboard already identifies two concrete problems and links directly to the affected resources. Keep that shortcut. The next screen should answer three questions before asking the operator to act. Which environment am I in? How current is this information? What happened?

I used a separate simulator app ID and the bundled Komodo Demo. I walked through first launch, adding a connection up to credential entry, all five main tabs, both dashboard incidents, alert filtering and detail, stack search, service status, inline and fullscreen log search, container filtering and theme switching. I did not submit infrastructure actions. These are inspection findings, not measured user error rates. Android, larger text, VoiceOver and live backend behavior need separate testing.

## First release priority

### 1. Give each operational state one clear next step

From Resources → Stacks → Staging Stack, the title says **Deploying**. The update banner offers **Redeploy**, the primary button says **Deploy**, and its neighbor says **Cancel deploy**. From Dashboard → Billing Image, the failure banner offers **Build**, the main button says **Run build**, and the screen opens on editable Config. Both flows put another run ahead of understanding the current one.

- While deploying, replace the primary button with **View progress** linked to the active update. Keep a confirmed **Cancel deploy** only where supported. Defer the image update prompt and remove duplicate starts from the overflow menu until the run settles.
- On a failed build, open the relevant execution from the dashboard. Show the failing step, last useful error and elapsed time where available. Keep one **Run again** action and a route to Config. If the run cannot be identified, open filtered history instead of guessing.
- **Verify** by opening a deployment started elsewhere. There should be one route to its progress and no competing launch action. A failed-build shortcut should expose failure output in one tap from Home.

Implementation pointers: [Stack action bar](../../lib/features/stacks/presentation/views/stack_detail/stack_action_bar.dart) and [build banner](../../lib/composition/builds/build_detail_sections.dart). The stack action bar routes Deploy to the redeploy action. This review did not test whether Core accepts a duplicate.

![Deploying stack with three competing actions and failed build with two run buttons](ux-0.10.1/actions.webp)

### 2. Make connection identity and data freshness visible

The first screen after choosing Komodo Demo is simply **Dashboard**. The connection name appears under Settings. Opening Staging Node shows **Server is unreachable** alongside 0 B/s, 0.00 load, 0% memory and 23% disk. Refresh returned the same presentation. A reader cannot tell when those values were measured. The [server header](../../lib/features/servers/presentation/views/server_detail/server_header.dart) renders supplied metrics independently of the reachability banner.

- Put the active connection name in a compact header control on Home and resource details. Include connection and target in action confirmations. Distinguish the demo with text even in monochrome.
- Show **Last sample · 10:08** only with an actual sample timestamp. Otherwise mark freshness unknown or show a dash for missing measurements. Separate the last attempted check from the last successful sample. Refresh should report its outcome.
- Replace Prune in the offline action row with **View alert** or **Connection details**. Keep maintenance in the menu. On Home, identify how many servers contributed to averages.
- **Verify** with a disconnected server and a genuinely idle online server. The two must be distinguishable without relying on color or interpreting zero as an error.

![Dashboard attention shortcuts and unreachable server with unlabeled metric freshness](ux-0.10.1/triage.webp)

### 3. Open logs with room to read and keep their source visible

On Staging Stack → Logs, only about three entries fit between the toolbar and footer. A swipe inside the output leaves the large summary in place. Focusing Search already collapses it and reveals more entries even with the keyboard open. Full screen then changes the title to **Server logs**, losing the stack name.

- Reuse the compact search layout immediately on selecting Logs. Pin the resource name, tabs and controls. Let the user expand the summary. Use **Staging Stack · Logs** in fullscreen and carry the selected service, query and scroll position across both layouts.
- Label the green dot **Live** or **Paused**. When reading older lines, hold position and offer **Jump to latest** with a new-line count. Distinguish a pending search, zero matches and an unfiltered stream.
- **Verify** that at least ten normal one-line entries fit at this screen size before interacting, and that fullscreen still names the source after a search.

The [stack detail view](../../lib/composition/stacks/stack_detail_view.dart) leaves the [shared log explorer](../../lib/shared/logs/server_log_explorer.dart) title at its default. The unfiltered demo results shown below are a separate issue discussed at the end.

![Inline stack logs showing about three entries and fullscreen logs titled Server logs](ux-0.10.1/logs.webp)

## Next improvements

### 4. Separate unresolved incidents from historical severity

Notifications shows a badge of 2. Alerts mixes resolved and open rows. Tapping **Critical 1** returned only a resolved Edge Config incident. The row showed Resolved in place of its severity. The count makes sense across history but can send an operator looking for a live emergency.

Default the badge entry point to **Open (2)** and offer **History** beside it. Scope severity counts to the selected set. Show severity and resolution separately, sort open items by severity then recency, and label the Updates badge by what it counts. Keep direct resource links. **Check** that this demo opens with two warnings and zero open critical incidents, while History still exposes the resolved critical event.

![Mixed alert list and resolved result of the Critical filter](ux-0.10.1/alerts.webp)

### 5. Use the same health vocabulary across Home and Resources

Resources says **5 Stacks · All healthy**. The list includes Deploying and Stopped. Home → Ops pulse already gives a more useful breakdown. The [resource tile](../../lib/composition/resources/resources_view.dart) uses All healthy whenever a nonempty collection has no items matching its failure predicate. A deliberate stop may be fine, but operators still need to see it.

Reuse the Ops pulse counts on the tile, for example **3 running · 1 deploying · 1 stopped**. Let a status open its filtered list. Keep the whole tile as the route to all five. Put a visible filter control beside Search on lists, since Stacks currently reveals Filters only after opening the keyboard. For larger installations, add a Resources search across names and server names with resource type and parent shown in each result.

![Resources health summary beside the underlying stack states](ux-0.10.1/inventory.webp)

### 6. Make container lists easier to scan and empty results actionable

Two full containers fit below three large selectors. Every card repeats image, networking, disk I/O, CPU and memory. Choosing **Problems only** yields **No containers found** and a suggestion to check servers, even though the previous view contained running containers. The red 1 on Search represents a filter and resembles the incident badge.

Keep server scope and Problems visible, move sorting into a compact control and offer a dense row with name, server, status, CPU and memory. Expand for ports, image and I/O. Use a neutral filter count. For a successful filtered read, say **No matching containers on responding servers** and offer **Clear filters**. Show unavailable servers separately. Reserve setup guidance for an empty inventory and Retry for a failed read. **Check** that one tap restores the previous inventory without changing the chosen server.

![Container inventory and the empty state after selecting Problems only](ux-0.10.1/containers.webp)

### 7. Make first launch an explicit choice

A fresh installation lists a loopback address under Saved connections. **Add connection** expands below the branding, instructions, saved connection and a large Cancel adding button. The API fields fall below the fold while the demo remains selectable.

Offer **Connect to Komodo** and **Explore demo** with “Sample data on this device. No credentials needed.” Show saved connections once the user has added one. Give setup its own page with a standard back control, URL first, key and secret together, optional display name last. Preserve combined key/secret paste and place the instructions behind **Where do I get a key?** Keep entered values through retry. **Check** that a new user can identify the demo and see where to enter credentials without scrolling past unrelated choices.

![Fresh connection picker and expanded setup form](ux-0.10.1/onboarding.webp)

## Demo reliability matters for the first session

Fix these alongside the UI work so the walkthrough itself teaches the correct behavior. They do not establish production API defects.

- Searching stack logs for `error` continued to show unrelated lines after refresh and submission. The [demo handler](../../lib/core/demo/handlers/read.dart) returns the same fixture for GetStackLog and SearchStackLog. Apply query options and include matching and no-match tests.
- Staging Stack showed two services in the list and five in detail, plus “Primary deployment stack.” The demo returns one shared service list and a [fixed description](../../lib/core/demo/fixtures/workloads.dart). Derive list counts and detail from the same per-stack data.
- Billing Image showed Failed in its header and a newer successful run under Logs. Tie the demo alert, latest execution, timestamps and status to one run history. The Ops pulse breakdown on the right is worth reusing across screens.

![Billing Image failure header with a successful latest run and the dashboard Ops pulse breakdown](ux-0.10.1/activity.webp)
