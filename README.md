# Huddlz iOS

Native iOS app built with Swift and SwiftUI. Public discovery connects to huddlz.com without signing in. No third-party dependencies.

## Requirements

- Xcode 26.6 for native behavior tests; CI also checks stable Xcode 27.3, build 27C47
- Swift 6 language mode for the app and both test targets
- An iOS 26.5 simulator runtime for the default local test command
- Minimum supported OS: iOS 26.0; iPhone and iPad supported by the template. Use iOS 26 as the baseline; guard APIs introduced in later releases with availability checks.

## Run

1. Open `Huddlz/Huddlz.xcodeproj` in Xcode.
2. Select the `Huddlz` scheme and an iPhone simulator.
3. Press Command-R to build and run.
4. Press Command-U to run tests.

## Use another API server in Debug

Debug and Release default to `https://huddlz.com`. To use a different server in Debug, create `Huddlz/Local.xcconfig` beside `Debug.xcconfig` and rebuild. Git ignores this file. For example, to reach a server running on your Mac from the iOS Simulator, use

```xcconfig
HUDDLZ_API_BASE_URL = http:/$()/localhost:4000
```

Keep the `$()` between the slashes. Xcode treats `//` as a comment. On a physical device, use an HTTPS address the device can reach. Sign in separately on each server. Remove the override and rebuild to return to production and its saved session.

Release builds and fixture tests ignore the local override. Share and legal links still open huddlz.com.

## Physical device setup

Add your Apple account in Xcode Settings, then select your development team under the app target's Signing & Capabilities tab. Automatic signing is enabled. Use the same team for test targets when testing on a physical device.

The initial bundle identifier is `com.huddlz.Huddlz`. Confirm the organization's identifier before registering the app for distribution.

## Layout

- `Huddlz/Huddlz/`: SwiftUI app entry point, discovery feature, shared UI, and assets.
- `Huddlz/HuddlzTests/`: Swift Testing unit test target.
- `Huddlz/HuddlzUITests/`: XCTest UI and launch tests.

Keep new code grouped by feature as features are added. Add shared UI and networking code when needed. Store private server credentials on the backend, never in the app or repository.

## Tabs

Discover, Agenda and Groups open on a band of plaza with a headline and the Account button. A sheet slides up over it as you scroll. On Discover and Groups, search rides the top edge of that sheet and stays when the band is gone. Results update as you type. The keyboard’s Search key dismisses the keyboard. Clearing the field keeps the current filters or group scope. Switching tabs preserves each tab’s search. A link above the results carries a search to the other tab.

## The plaza

Discover opens on a live crowd of little people, drawn with Metal. They spell “huddlz” or the city you chose (a long one breaks in two, where a book would hyphenate it), act out what the page’s huddlz are about, and spell your search as you type it. The plaza shrinks while you search so results stay above the keyboard. Tap the plaza and you run in. A huddl without a cover photo shows its crowd at the top of its page, and once you RSVP you are in it. The Account sheet spells your name, and “bye” after you delete your account.

- `Plaza/Plaza.swift` moves the people and the camera. `PlazaScenes.swift` holds the eighteen scenes and `PlazaKind.swift` picks one from the words in a title, using the website’s lists. None of these import SwiftUI, so `swift test` covers them.
- The shaders are Swift text in `PlazaShaders.swift`, compiled when the app starts. Xcode’s separate Metal toolchain is not needed.
- A plaza rests when it is out of sight or a sheet covers it. It holds a pose with Reduce Motion, and Discover also has a pause button.
- `PlazaPace` keeps the crowd from holding up scrolling and typing. It draws up to 60 frames a second, and fewer when each one takes too long. Low Power Mode and a hot phone get 30 at most.
- `Shared/BandPage.swift` is the page every tab uses: a band of plaza with a sheet that slides over it. It uses a plain stack on purpose. A lazy one sometimes never finished laying out the page, and the app froze mid-scroll. Use its `refreshes` instead of `refreshable`, because SwiftUI cancels a refresh when the page redraws.
- The ground follows the appearance: sunflower in light, indigo with lamps in dark, and sunset from 5 to 8 PM in light, on every tab.
- VoiceOver reads what the Discover crowd is doing and offers “Join in”. Each house is a button that says whether its lights are on. VoiceOver skips the crowds on cards, whose words say the same things.
- At accessibility text sizes the headers scroll away with the page, so text has the whole screen.

Colors, type and buttons live in `Shared/HuddlStyle.swift`. The typeface is Archivo, the website’s, bundled as a variable font.

The launch screen is the plaza’s plain ground color, with no words or logo. Apple asks for a launch screen that looks like the first screen and says nothing of its own.

## Agenda

A strip shows the next two weeks, or as far as your last plan, with a little you on each day you have plans, and a faded one on days you are waitlisted. It stays at the top as you scroll. Tap a day to go to it. The strip follows as you scroll. The headline counts going and waitlisted separately. The next huddl is a ticket; the rest follow under their days. Agenda shows upcoming RSVPs and waitlist places, soonest first. Each day uses the huddl’s time zone, so a heading may repeat when events cross time zones. Rows show the start time, venue and attendance. Tap a row to open the huddl. RSVP changes in the app update Agenda. Changes on the website appear on the next load. An empty Agenda links to Discover. A failed request offers retry. Signing out clears the list.

The tab uses the authenticated `GET /api/json/huddlz/upcoming?filter[attendance_state][in][]=confirmed&filter[attendance_state][in][]=waitlisted` route with the account client’s cookie-free, redirect-free session. The route returns every match with no pagination (verified September 12, 2026: the filter is accepted and `page[limit]` is ignored), sorted by start time, and the app sorts again before grouping. Responses for a previous account are discarded, and rows without an RSVP are dropped.

## Groups

Each group is a house on a street. While you search, the street shrinks so the list stays above the keyboard. A group’s house keeps its shape and paint, worked out from its ID the same way the website does. The lights are on when a huddl is coming up. Coming back from a group leaves the street and the list where you were; pull down to refresh them. All groups opens first. Visitors can browse and search public groups before signing in. Your groups offers sign-in when needed. Both scopes keep the current search and open the same group pages.

All groups uses `GET /api/json/groups/search` with an optional `search` term. Load more adds public groups in batches of 20 and offers retry after a failure. For signed-in members, the app follows the pages of `GET /api/json/groups/mine` to mark memberships and search all of Your groups by name. Both lists follow only links on the same host and route.

Joining a public group is separate from RSVPing. The group page checks membership by filtering the signed-in list by group ID and requesting `owned_by_me`. Owners cannot leave. Join uses `POST /api/json/group_members/join`. After the person confirms leaving, the app matches the single membership ID shared by `group_members/mine` and `group_members/by_group` before sending `DELETE /api/json/group_members/{id}`. Leaving releases spots in members-only huddlz and refreshes Agenda.

## Public discovery

Discover opens with the next huddl as a large card, then lists the rest by day. A search shows only the list. Rows show a thumbnail, start time, time zone, title, group and venue. Group pages use the same rows with a date. A huddl or group without a photo gets a still of the crowd or its house. Going and Waitlisted include both an icon and text. The date, location and event type filters scroll horizontally. Pull down to refresh. A failed refresh keeps the current rows and filters and offers retry. Scrolling near the last row loads the next batch. A failed batch can be retried in place.

The huddl page opens on a full-width cover, or the live crowd when there is no photo, then the event-type pill and title, a card with the day and time range in the event’s zone (an end on a later day is spelled out, and the zone’s everyday name, such as “Central Time”, sits beneath when it differs from the phone’s) and the hosting group, the venue map when applicable, online joining, the description, notes from the organizers, and who’s going. Only people who are going can see who else is, and someone on the waitlist is told so. The first time an RSVP goes through, the plaza fills the screen and you join the crowd; Done returns to the page. Changing your mind and RSVPing again only puts you back in the crowd on the page. Canceling an RSVP or leaving a waitlist asks first. The tab bar steps aside on huddl pages to make room for the RSVP row. The RSVP row with its one action floats at the bottom so it stays in reach while reading. Once the title scrolls under the navigation bar, the bar shows the huddl’s name; the group page does the same with the group’s name. The bar also offers Add to Calendar, which opens Apple’s new-event sheet filled in with the huddl (no calendar permission needed), and Share, which shares the huddl’s page on huddlz.com once its group’s slug loads. Details show the hosting group in that card. Tap it to read the group’s description and location and browse its upcoming huddlz in the same cards Discover shows. Native back navigation returns through the group to the original huddl. Empty lists explain that no upcoming huddlz are scheduled; failed requests offer retry. Load more adds the next batch without removing existing cards. Missing or withheld host information leaves the rest of the details available without a host row. Signed-in details show whether you are going, waitlisted, or have not RSVP’d. The status refreshes when details open or the app becomes active, including changes made on the website. Anonymous browsing shows no personal-status claim. Failed or unreadable status requests keep the event visible with retry.

Online and hybrid details offer “Join online” when the API grants access to a joining link. The server limits access to confirmed attendees and group organizers. Signed-out visitors see an explanation; a missing link leaves the section without an action. Returning to the app checks access again, and signing out removes the link. Failed requests keep the huddl visible and offer retry.

In-person and hybrid details show a native map when Apple Maps resolves the venue to one result. If a numbered street returned by Maps conflicts with the supplied address, the app offers the original address as a search. Tap the address row to open that place in Maps and choose directions. The API currently supplies location text without coordinates; failed, empty, or ambiguous lookups keep the address available as a Maps search. Online events and unannounced locations have no map action. A separate live check on September 7, 2026 resolved both the DOS Coffee address in St. Augustine and the Jacksonville Beach venue to one place in Apple Maps.

Choose Anywhere to search for a city or postal code with Apple Maps. Up to four matches appear once you pause or press Search, and the sheet’s close button leaves without choosing. Select a place, then choose a distance of 5, 10, 25, 50, or 100 miles. The x on the location filter returns to browsing anywhere and keeps the search and filters. Use current location requests location access only after you choose that action, then uses a single fix to find nearby huddlz. Denied access or an unavailable location leaves manual place search available. Leaving the picker cancels a pending lookup.

The client uses cookie-free requests to the public JSON API. Signed-out browsing is anonymous. Signed-in browsing sends the session token for huddlz and group details so the server can check access and hide blocked organizers from listings. Public group search stays anonymous.

- `GET /api/json/huddlz` with `date_filter`, `query`, `event_type`, `search_time_zone`, and `page[limit]`.
- `GET /api/json/huddlz/{id}?include=group&fields[group]=name,slug` for details and the hosting group.
- `GET /api/json/groups/{id}` for the public group profile.
- `GET /api/json/huddlz/by_group?group_id={id}&page[limit]=20` for upcoming published group huddlz, ordered by start time.
- Pagination follows same-origin links returned by the API, restricted to the discovery route or the same group.
- Location searches add `search_latitude`, `search_longitude`, and `distance_miles`. Relative date filters use the selected place’s time zone when available, otherwise the device’s time zone.

Schema: https://huddlz.com/api/json/open_api; browser docs: https://huddlz.com/api/json/swaggerui. Verified September 8, 2026: the deployed schema exposes field sorting without the former duplicate `sort` parameter, and `sort=starts_at` returns HTTP 200. The app uses default ordering. Missing thumbnails use illustrations. The palette follows the web app: ink on paper with sunflower for what is chosen, purple for online huddlz and orange for hybrid ones. All adapt to dark mode.

## Accounts

Open Account from any tab to sign in with an existing Huddlz account. Successful sign-in uses the profile city unless a location or Anywhere has already been chosen for this search; text and other filters stay in place. Account sheets use labeled fields, a show-password control and a prominent sign-in button. They expand for the keyboard and accessibility text sizes. “Forgot password?” submits the email to the existing reset API, shows confirmation or a retryable error, and preserves the email on return to sign-in. The emailed link opens huddlz.com to choose a new password. “Create an account” submits a display name, email, password, and explicit acceptance of the linked legal documents. One password field with a show-password control replaces the second copy, and it counts down the characters still needed. Someone who has never signed in on this phone starts on “Join huddlz” instead of sign-in. Registration saves the session, then offers an optional home-city step, which names the huddl you were joining. Rejected forms keep entries available for correction. Use the pencil beside your name to edit it. The app sends the change through the authenticated GraphQL `updateDisplayName` mutation. Choose Home city to change your default search location.

After signup, choose a city, use current location, or select “Not now.” Location access is requested only after tapping that action. A detected location is resolved to a city center and shown for confirmation; the GPS fix is not saved as home. Confirming saves the city, coordinates, and time zone through the authenticated GraphQL `updateHomeLocation` mutation at `POST /gql`, then applies that city to the current search without clearing other filters. Failed saves keep the selection with retry and skip available. Later sign-ins and app launches read the current profile defaults again.

Authentication uses the dedicated JSON endpoints `POST /api/auth/register`, `POST /api/auth/sign_in`, `GET /api/auth/me`, and `DELETE /api/auth/sign_out`. Requests are cookie-free and do not follow redirects. Only the bearer token is saved, using device-only Keychain storage accessible while unlocked. Sign-in passwords are cleared after submission. Registration keeps passwords in memory for correction after a rejected request and clears them when the form is left or registration succeeds. The app checks a saved session on launch and when it returns to the foreground; expired sessions are removed, while temporary failures offer retry. Sign-out removes the local token before attempting server revocation, with clear feedback if the server cannot be reached. Public discovery remains available without an account.

Search badges use authenticated sparse requests to `GET /api/json/huddlz`, with `date_filter=all`, `fields[huddl]=attendance_state`, and repeated `filter[id][in][]` parameters for visible cards. Requests contain at most 20 IDs, combine brief visibility changes during scrolling, and use the account client’s redirect policy. Failed badge requests clear stale badges while keeping cards available; refresh or scrolling retries the lookup.

Personal RSVP status uses a separate authenticated `GET /api/json/huddlz/{id}?fields[huddl]=attendance_state` request. It sends the saved bearer token through the account client’s cookie-free session and rejects redirects. Status remains in memory; account changes and cancelled requests cannot apply a previous account’s response. The API’s `status` field identifies upcoming, in-progress, cancelled, completed and draft huddlz. Only upcoming and in-progress huddlz that have not ended accept changes. RSVPing while signed out opens the account sheet, then finishes the RSVP once you sign in or join. Pending requests disable the action; failures keep the current status and allow retry. Cancelled, completed, draft, and past events explain that RSVPs are closed. When an RSVP fails because the huddl is full, choose Join waitlist to send `PATCH /api/json/huddlz/{id}/join_waitlist`. Leave waitlist uses the same route as cancelling an RSVP. Successful changes refresh Agenda, joining access and search badges.

The authenticated `GET /api/json/profile` endpoint supplies the current home city, coordinates, time zone, and default radius. The app keeps this information in memory and requests it again after sign-in or session restoration on a new launch. An explicit place or Anywhere takes precedence, including when the profile response arrives late. Missing or failed profile data leaves unrestricted discovery and manual location search available. Search overrides do not change the saved profile or request device location permission.

The registration API still returns internal multiline exception descriptions for some validation failures (verified with an empty, rejected request on September 8, 2026). The app uses its own wording for password errors and displays concise API messages for other fields. Internal errors get a plain fallback message. Validation rules and confirmation email delivery remain backend responsibilities. Live checks did not create an account or send email.

## Reporting and blocking

The huddl page and the group page each have a More menu in the navigation bar. On a huddl it offers “Report organizer” and “Block organizer”; on a group, “Report group” and “Block group owner”, so a group with no upcoming huddlz can still be reported or blocked. Signed-out visitors see “Sign in to report or block”, which opens the account sheet in place. The menu appears once the page loads and stays hidden on a huddl the person organizes or a group they own. If that ownership check fails, the menu stays and the server refuses a report or block of yourself.

A report takes a required reason (a threat, harassment, spam or a scam, or something else, worded as on the website) and optional details of up to 1,000 characters, then thanks the person once. Only huddlz staff see reports, and the reported person is not told. A report the server turns down says why in the sheet and can be sent again; because the server accepts reports only from confirmed members, a refusal reminds the person to confirm their email address. Blocking asks for confirmation, says the person was blocked, and returns to the previous page. Huddlz the blocked person organizes leave search and group pages right away; the blocked person is not told. “Blocked people” in the account sheet lists them by display name, each with Unblock, and unblocking brings their huddlz back. An expired session during any of these returns the person to signed-out browsing and says so.

The app never learns who organizes a huddl or owns a group. Reports and blocks name the huddl or group, and the server finds the account behind it:

- `POST /api/json/account_reports/organizer` and `POST /api/json/account_reports/group` with `huddl_id` or `group_id`, a `reason`, and optional `details`.
- `POST /api/json/blocks/organizer` and `POST /api/json/blocks/group` with `huddl_id` or `group_id`.
- `GET /api/json/blocks` for the person’s blocked list and `DELETE /api/json/blocks/{id}` to unblock. A block already removed elsewhere counts as unblocked.
- `GET /api/json/huddlz/{id}?fields[huddl]=organized_by_me` and `GET /api/json/groups/{id}?fields[group]=owned_by_me` for the ownership check.

The server hides a blocked organizer’s huddlz only from the person who blocked them, so signed-in searches, their further batches, and group huddl lists send the session token. An expired session still browses, as a visitor. Discover waits for the saved session check so the first search runs once, as the right person; signing in or out re-runs the same search in place and keeps the cards until it lands. These routes come from [backend #707](https://github.com/huddlz-hq/huddlz/pull/707), which must deploy before this ships.

## Behavior tests

Run the store rules with `swift test` from the repository root. It needs no Simulator and takes seconds: the root `Package.swift` compiles every app file that does not import SwiftUI, so keep stores, clients, and models in files of their own, apart from views. Run the full local suite, UI journeys included, with `./scripts/test-behaviors.sh`. It uses four simulator workers, keeps build products between runs, and prints the elapsed time and paths to the log and result bundle. No tests are excluded. Use `HUDDLZ_TEST_WORKERS=2 ./scripts/test-behaviors.sh` on a Mac with less CPU or memory. Override `HUDDLZ_TEST_DESTINATION` or `HUDDLZ_TEST_DERIVED_DATA` when needed.

For focused work, pass Xcode test selections: `./scripts/test-behaviors.sh -only-testing:HuddlzUITests/RSVPUITests` or `./scripts/test-behaviors.sh -only-testing:HuddlzTests/RSVPBehaviorTests`. Command-U also runs the full suite; the shared scheme allows parallel UI execution. Discovery journeys are split into browsing, pagination/refresh, location, venue, and artwork classes so Xcode can distribute them independently. Registration, manual city selection, and location-permission journeys also have separate classes. Test names describe the behavior they protect.

Measured locally on September 10, 2026 with Xcode 26.6, iOS 26.5, and reused build products: the previous serial full run took 18m49s; two workers took 9m40s; two four-worker runs took 5m36s and 5m37s. Each full run passed 110 tests / 149 executions with no skips. A cold build or a Mac with fewer resources will take longer.

Most behavior tests use Swift Testing at the store edge: the real store and client, with only the network faked by `HTTPFixture`. Each test acts as a person would (search, load more, retry, sign in) and checks the state they would see, so refactors that keep behavior keep tests passing. Error, retry, filter, pagination, and race rules belong there and run in seconds. UI tests are slow, so they cover the core journeys and their wiring: signing up, signing in, discovering, RSVPing, deleting an account, and system handoffs only the app can show, such as permission prompts, Maps, and the native refresh spinner. When a store test covers a rule, don't repeat it in a UI test. `AGENTS.md` has the full rules.

UI tests pass a response script through `HUDDLZ_UI_HTTP_SCRIPT`. The debug build uses it only at the HTTP boundary; requests, decoding, state, and views remain real. A missing or invalid scripted response fails locally instead of contacting production. Release builds exclude this hook.

State timing tests hold and release responses explicitly, so cancellation and overlapping searches do not depend on sleeps. Refresh tests cover retained cards, failure, cancellation, and a newer search superseding a pending refresh. A visual test delays the HTTP response and captures the native spinner during refresh; restoring the conflicting search integration makes this test fail. Keep live API smoke checks separate from this deterministic suite.

A pagination UI test scrolls through real cards and verifies bottom progress and a stable scroll position. State tests cover retry after a failed batch, a repeated batch, overlapping requests, the final batch, and old responses arriving after a new search. Pagination observes refresh state in its own footer view; observing it in the view that owns refresh hid the native spinner on iOS 26.5. Discover uses one lazy stack. Search scrolls with the feed on both iOS 26 and iOS 27. On iOS 26, putting it in a navigation drawer or top inset caused the feed to freeze while paging.

Account tests use real Keychain entries with unique test service names, plus HTTP fixtures for the authentication endpoints. UI journeys sign in, request a password reset, and register with explicit legal acceptance; each signs out to remove its saved token. Store tests cover incorrect credentials, reset errors and retry, rejected registration fields, relaunch, and sign-out. State tests verify credentials and bearer headers, session expiry, retry after transient failures, and local sign-out when server revocation fails. When sign-in is only a precondition, `launchWithSavedSession()` seeds a real token in the isolated test Keychain and uses normal account restoration. The helper removes the seed from subsequent launch environments, so reopening after sign-out cannot silently recreate a session. Sign-in, registration, and sign-in detour journeys still use their real forms. Test-session namespaces and session seeding are excluded from Release builds and never read the normal app session. Account completion waits allow up to 60 seconds and return as soon as the expected UI appears. CI diagnostics showed real Simulator Keychain saves and deletions taking tens of seconds; short UI deadlines failed while those operations were still running. A delayed HTTP response reproduced the original timeout during diagnosis; routine tests keep responses immediate. These behavior checks verify completion, not Keychain speed.

Artwork tests send PNG bytes through an HTTP fixture and verify visible image pixels in cards and details. Missing images, failed requests, and unreadable image data retain the fallback illustration. A malformed image URL does not prevent the event from loading.

The app uses the API’s resolved `image_url`, with `thumbnail_url` retained for older responses. After [backend #430](https://github.com/huddlz-hq/huddlz/issues/430) deployed, live event artwork and the group image fallback were verified in discovery; the group image also appeared in event details on September 7, 2026.

Place-search tests replace Apple’s external Maps search and exercise the real request, map-item conversion, state, and views. UI fixtures use `HUDDLZ_UI_MAP_SCRIPT`; when UI HTTP fixtures are active, place lookup also fails locally on missing fixtures. Both fixture hooks are excluded from Release builds.

Signup-location tests use native permission prompts and simulated device location, with external Maps responses supplied by `HUDDLZ_UI_MAP_SCRIPT` and `HUDDLZ_UI_REVERSE_CITY`. Reverse lookup fixtures require the HTTP test script and never fall through to live lookup. Tests cover confirmation, skipping, city-center coordinates and time zone, failed saves, permission denial, unavailable location, and cancelled lookups. Separate read-only checks on September 8, 2026 confirmed the deployed GraphQL mutation and its inputs; no real profile was changed. Live Maps checks resolved a Kansas City coordinate to a city center and time zone, and manual St. Augustine search returned a complete city. Reverse lookup returned no match for two St. Augustine coordinates; the app leaves manual search and skipping available in that case.

Venue-map UI tests control the external place lookup, render the native map, and tap the address to launch Apple Maps. Store tests cover unavailable and ambiguous lookups and which huddlz have no map action. Swift Testing also verifies the exact place coordinates and encoded address sent to Maps. Map tiles and the Maps app remain system services; assertions do not depend on their live search results or tile imagery. Handoff tests allow up to 30 seconds for Maps to enter the foreground and keep it alive between fixture cases, then terminate it at test teardown. CI has delivered its foreground update more than 12 seconds after a tap; short launch deadlines can fail even when the link works. A failed handoff saves a screenshot.

A current-location UI journey uses Apple’s simulated device location and the real system permission prompt to find nearby results. Store tests replace Core Location to cover permission, denied access, unavailable and stale fixes, and retry. The `HUDDLZ_UI_LOCATION_FAIL_FIRST` fixture still lets a UI test fail one external location request; it requires HTTP fixtures and is excluded from Release builds.

Profile-default tests cover sign-in, relaunch with a changed profile city, explicit location precedence, missing and failed profiles, and signing out during a pending profile request. Held HTTP responses make race tests deterministic. UI tests verify nearby cards, the city and radius controls, and clearing the location. Separate read-only checks verified the deployed profile route rejects anonymous access with 403; authenticated response handling is tested against the documented contract with fixtures, without reading or changing a real profile.

Host behavior tests open a card through the real request, decoding, and UI. They check the matching group name and details with missing or withheld host information. A UI journey opens the host and returns to the huddl. `GroupDetailStore` tests cover empty lists, unavailable groups, and retrying initial and later huddl batches. Separate read-only checks on September 9, 2026 returned HTTP 200 for a public group and its 16 upcoming huddlz. No account or profile was changed.

Attendance behavior tests cover confirmed, waitlisted, and absent RSVPs after sign-in and relaunch, refresh after a background change, retry while preserving public details, and no status claim while signed out. Native Keychain storage and real decoding remain in the path. Held HTTP responses cover sign-out races; malformed or mismatched responses must report errors instead of an absent RSVP. Separate read-only checks on September 9, 2026 verified the deployed schema and anonymous `attendance_state` response. Authenticated behavior uses fixtures; no real RSVP was read or changed.

Moderation tests drive `ModerationStore`, `BlockedPeopleStore`, `DiscoveryStore`, and `GroupDetailStore` with a real signed-in `AccountStore`. For both huddlz and groups they cover what a report and a block send, refusals and their reasons, retry, a second tap while a block is on its way, expired sessions, the ownership check, listing and unblocking, and blocked organizers leaving search and group pages. UI journeys block an organizer from a huddl, report then block a group with no upcoming huddlz, unblock from the account sheet, and sign in from the menu as a visitor. Every response is a fixture; no real report or block was sent.

Search-badge tests cover going, waitlisted, and unmarked cards, foreground and pull-to-refresh updates, sign-out, stale-response rejection, failed refresh recovery, and bounded batch requests. HTTP fixtures preserve repeated query parameters for ID arrays. Separate read-only checks on September 9, 2026 verified that the deployed sparse search endpoint accepts the ID-array filter; no real RSVP was read or changed.

## Continuous integration

GitHub Actions runs these jobs:

- **Store rules** (1m20s on November 9, 2026) runs `swift test` on the Mac with no Simulator: the 90 Swift Testing rules.
- **Behavior tests** runs every UI journey across four Simulator jobs side by side. The first three jobs run the classes listed for them in the workflow; the last, `everything-else`, skips those classes, so a new test class runs there without an edit. It also runs the store rules again inside the Simulator. The four jobs took 9 to 12 minutes on free hosted runners, about seven of them before a job's first test starts.

When those jobs run depends on whether main has a [merge queue](https://docs.github.com/en/repositories/configuring-branches-and-rules-in-your-repository/configuring-pull-request-merges/managing-a-merge-queue), which the **Choose Simulator jobs** job checks on every run:

- With a merge queue, a pull request runs the store rules and the compiler check only, and hears back in about two minutes. Choosing "Merge when ready" puts it in the queue, which runs every UI journey on the exact commit that would land. A failure there keeps the change off main. A push to main then runs five core journeys on one Simulator (`CORE_JOURNEYS` in the workflow), which also keeps the Simulator cache on main for the queue to restore.
- Without a merge queue, every pull request and every push to main runs every UI journey.

The queue is the gate for every contributor. To see a UI journey fail sooner, run `./scripts/test-behaviors.sh` on a Mac before you queue.

Each Simulator job builds before it boots, because a booting Simulator slows the build sixfold. A hosted runner's Simulator has never booted, and its first boot took 1 to 8 minutes, so one run caches the booted Simulator's data and later runs on the same runner image restore it. Cloning Simulators for parallel workers took longer on hosted runners than the whole serial run. Each job must pass with no skips. The required “Native behavior tests” check passes only when the store rules, the Simulator jobs for that event, and the Xcode 27.3 compiler check succeed. You can also start it from Actions → iOS tests → Run workflow.

Simulator builds use ad-hoc signing so tests can exercise the real Keychain. Disabling signing prevents Keychain access; no signing certificates or developer team are required for these simulator tests.

The behavior-test jobs use Xcode 26.6 and an iPhone 17 simulator running iOS 26.5 on `macos-26`. The separate required compiler job uses [stable Xcode 27.3 (27C47)](https://developer.apple.com/documentation/xcode-release-notes/xcode-27_3-release-notes) and the iOS 27.3 SDK to build all test targets in Debug and the app in Release. It verifies the compiler version and build. Both checks must pass; a successful build does not count as a behavior-test pass. No signing certificates or production credentials are required.

GitHub’s [`xcode-27` runner](https://github.blog/changelog/2026-10-15-xcode-27-runner-image-generally-available/) provides Xcode 27.3 at `/Applications/Xcode_27.3.app`. See the [latest-compiler inventory](https://github.com/actions/runner-images/blob/main/images/macos/xcode-27-arm64-Readme.md) and [behavior-test runner inventory](https://github.com/actions/runner-images/blob/main/images/macos/macos-26-Readme.md). The compiler job saves Debug and Release build logs as `ios-latest-compiler-results` for seven days.

The October dependency review enabled Swift 6 for all targets. The [October 19 Xcode 27.1/iOS 27.0 attempt](https://github.com/huddlz-hq/huddlz-ios/actions/runs/39250596328) reproduced twelve UI failures: Discover search and tab navigation, search filters and refresh, artwork rendering, and registration legal links. Its remaining group also reached the 30-minute job limit before completing. The [Xcode 27.1/iOS 26.5 fallback](https://github.com/huddlz-hq/huddlz-ios/actions/runs/39254783542) downloaded the supported runtime and compiled successfully, but XCUITest failed to initialize with “Timed out waiting for AX loaded notification.” That host failure does not establish a behavior pass or an app regression. Keep native behavior execution on the known-working Xcode 26.6/iOS 26.5 runner while requiring latest-compiler compatibility. No tests are skipped or weakened. Full Xcode 27.1 runtime adoption and the iOS 27 UI migration remain deferred.

Open Behavior tests on a PR to see its Xcode logs. Each job saves an `ios-test-results-…` artifact for seven days with the build and test logs, test summary, and an `.xcresult` bundle you can open in Xcode.

Joining integration tests cover opening the system browser, hybrid organizer access without an RSVP, revoked access on app return, sign-out, retry, and the absence of an online section for in-person events. Held HTTP responses verify sign-out discards a pending link; malformed URLs and responses for another huddl cannot produce an action. The client requests `visible_virtual_link` through an authenticated, cookie-free sparse detail request and accepts absolute HTTP(S) URLs. Separate read-only checks on September 9, 2026 verified the deployed schema and a null link in an anonymous response. No real private joining link was fetched or opened.

RSVP integration tests cover the native sign-in detour, RSVP/cancellation, leaving an existing waitlist, pending requests, full and failed requests, closed events, joining access, and search badges. Swift Testing exercises real requests and Keychain sessions, including expired sessions, old responses after a fresh sign-in, and a status read completed after a successful RSVP. Live checks for this change read only the deployed OpenAPI contract; no real attendance was changed.

Use the current product names and deployed API routes. The backend refactor removed the old “my-” naming; do not introduce that prefix in new UI, documentation, or assumed API paths. Upcoming plans belong to the regular huddlz experience.
