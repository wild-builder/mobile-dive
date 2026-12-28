# Mobile Dive website

Static Firebase Hosting site for the iPhone beta. Run `bash Website/verify.sh` from the repository root. It checks local links, the rules the content security policy sets and the total size, and restores the hash-pinned legacy update for already installed desktop clients. The site does not advertise desktop downloads. Both old download URLs redirect to setup.

The pages are written by hand with Tailwind classes. The phone and its demo are in `src/site.css`. After changing a page or that file, build the stylesheet:

```sh
cd Website
npm ci
npm run css
```

Preview with `python3 -m http.server 8916 --directory Website/public --bind 127.0.0.1`. Use the hosting emulator for clean URLs and redirects.

`public/site.js` plays the demo as the page scrolls. Without JavaScript the first example shows its result, and with Reduce Motion every example does. The app pages come from the isolated simulator suite. The phones and landscapes are original 3D renders. Apple devices use their system font, others load Instrument Sans, included under the SIL Open Font License.

All Get the beta links point to `/waitlist`. Keep the public TestFlight invitation out of the site. The hosted form writes to `betaWaitlist`, separate from the original `waitlist`. Document IDs are SHA-256 digests of normalized email addresses. Firestore records the first signup as the document creation time. Duplicate requests refresh `lastRequestedAt` and cannot turn a previous no into a yes for `allowPallavNews`. Local and fork previews never write to production. The form collects requests only. It sends no mail.

Run `firebase emulators:exec --only firestore --project demo-mobile-dive 'node tests/waitlist-rules.mjs'` from Website with Java 21 available to check the write rules. The tests use the default emulator port, 8080.

For an authorized release, use `firebase deploy --only hosting --project mobile-dive` from Website. When the rules change, compare the active rules first, then deploy `--only firestore:rules` separately before Hosting. Never deploy test data.

## Website analytics

The Firebase-linked GA4 property is `mobile-dive` (571777162). The web stream is separate from the iPhone app. [User acquisition](https://analytics.google.com/analytics/web/#/a199090997p571777162/reports/explorer?r=lifecycle-user-acquisition-v2) shows Total users by first source. Select First user source / medium for referring sites and choose `waitlist_join` under Key events for attributed signups. [Demographics](https://analytics.google.com/analytics/web/#/a199090997p571777162/reports/explorer?r=user-demographics-detail) shows countries. [Realtime](https://analytics.google.com/analytics/web/#/a199090997p571777162/realtime/overview) is useful during a launch.

Use a tagged link when sharing somewhere that strips referrers, for example `https://skydiveios.com/?utm_source=x&utm_medium=social&utm_campaign=beta`. Use short public labels (letters, digits, hyphens and underscores), never personal information. Visits with no source may appear as direct.

The tag records one page view per document, a `waitlist_click` for a waitlist link and a `waitlist_join` after a confirmed write. Google’s automatic event detection and user-provided data capabilities are off. Apply page settings before initializing the Google tag to prevent a duplicate page view. Never pass form input, address keys or the news preference into the tag.

Analytics counts browsers. Where analytics cookies are set, a six-month browser flag suppresses repeated signup events. Storage restrictions, opt-outs, blocked scripts, cleared cookies and multiple devices can change the numbers. For the exact number of distinct saved addresses use a Firestore count aggregation on `betaWaitlist`. Keep legacy `waitlist` separate. Do not enable analytics on preview origins.
