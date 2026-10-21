# Screen loading

The shared `GameLoadingView` displays the existing dumpling animation during
initial loading of the app, main hub, map, quests, rewards, wardrobe and sticker
album. It fits within the available area with 16-point margins and a maximum
size of 220 points. It has no visible caption; VoiceOver gets a separate
English/Russian loading label from the string catalog.

Initial content stays hidden until its request succeeds. Valid empty results
are shown only after success. Failures show an error and Retry, including during
app startup. Cancellation, including a late repository failure after leaving,
does not turn into a load error. Loaded content stays visible during background
refresh, and multistep loads publish their results together after success.

The main hub also waits for every mounted scene image, including the background,
face and clothing, before revealing the whole scene. It discovers the asset IDs
from the layout, prepares one retained image snapshot, and publishes that batch
together. Readiness comes from the completed batch, so stale preferences in
cached navigation/button views cannot keep the loader visible. Missing artwork
settles on its existing placeholder. Returning to the main hub reuses its snapshot.
The root flow bootstraps only while its initial state is loading; navigation back
does not tear down the hub and restart the app's initial loader. The hub still
refreshes its profile on appearance.

Square body/head exports are registered to the clothing artboard at y=53 source
pixels; the body also needs x=-8. Headwear uses the full clothing canvas. Rendered
pixel checks cover the sleeve and boot boundaries, and a navigation test checks
the visible main scene after repeated pushes and pops.

Saving actions, other screens' image placeholders, determinate quest progress, gift opening,
and the system launch screen keep their existing behavior. There is no minimum
loader display time. Artwork, orbit and spin speeds are unchanged.

## Verification

- `ScreenLoadingTests` uses a suspended repository to verify initial waiting,
  success, empty profiles, retry, cached refresh failures, late cancellation
  failures, task identity and cancellation when each screen disappears.
- Hosting snapshots cover the six data screens at 320×568, 568×320 and 1194×834,
  plus initial errors and small/background loading views.
- Bundle checks cover both artwork assets and English/Russian accessibility labels.
- The motion test compares rendered frames in an active scene against the actual
  system Reduce Motion preference.
- Related MainViewModel, PhoneFlow and MapAndAnalytics tests are included in the
  final iPhone run. Screens also ran on iPad mini Simulator.
- Deployment target remains iOS 16.0. Physical-device and spoken VoiceOver checks
  are not covered by these simulator tests.

Selected screenshots are in [evidence/loading](evidence/loading).
