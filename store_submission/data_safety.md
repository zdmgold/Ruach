# Data safety and privacy answers (draft for the store forms)

Status: draft written from the app as built. Check every answer against the final build and Google's current AdMob data-disclosure page on the day of submission; nothing here has been entered in a console yet.

## What the app does with data

| Item | What happens |
| --- | --- |
| Account | None. No sign-in, no backend, no sync |
| Progress, settings, best times, ghosts, bookmarks | Stored only on the device (one JSON file and a settings store). Never uploaded |
| Crash log | Kept on the device. The player can email it; nothing is sent automatically |
| Scripture | Curated verses are bundled. The optional Bible reader downloads one static pack file (about 1 to 2 MB) per language from the project's own website, only after the player agrees; the host sees an IP address and the file requested, nothing from the game. The pack is verified by SHA-256 and kept on the device; the player can delete it in Settings. Search, bookmarks and highlights stay on the device |
| Remote flags | A static `flags.json` on the project's website; no data is sent besides the normal web request |
| Purchases | One non-consumable, Remove Ads, through Google Play Billing or Apple StoreKit. The store holds the purchase; the app reads the entitlement |
| Analytics and crash SDKs | None |

### Answers that change because of the reader

- Data collected by the developer: still none. A pack download is a normal web request to the developer's own static host; no identifier, account or game data is sent, and nothing is logged by the app server (there is none). Mention the IP address in the policy (done).
- Data shared with third parties: unchanged (AdMob only). The pack host (Cloudflare) acts as a processor serving a file.
- Network use: the reader adds a user-initiated download over HTTPS; the INTERNET permission is already declared for ads.

## Ads (the only third party that collects data)

Google AdMob shows banners, interstitials and opt-in rewarded videos. Google's own disclosure says the ad SDK may collect, and may share with Google, the advertising ID and other device identifiers, approximate location from the IP address, and diagnostics and ad interaction data. Answer the Play data-safety form and the Apple privacy labels to match Google's current guidance for AdMob.

- Consent: Google's User Messaging Platform form is shown in the EEA, UK and Switzerland, and no ad is requested before it allows it. A Privacy choices row in Settings reopens it when Google says it is required.
- iOS: the App Tracking Transparency prompt follows Google's ordering with UMP; the usage string is in Info.plist.
- Rewarded ads are always the player's choice. Nothing is locked behind an ad.

## Audience

The app is rated for ages 13 and over and ads are configured for that audience. If the owner decides to aim the game at young children instead, this changes: the Play Families policy and Apple's Kids rules would apply, personalised ads and the ad SDK's identifiers would have to be switched off, and these answers would be rewritten. That decision is still open (see docs/decisions.md).

## Console steps only the owner can do

- Block sensitive ad categories in AdMob (dating, sex, politics, gambling; consider religion).
- Replace the Google test ad unit IDs with production IDs.
- Publish `app-ads.txt` on the website domain and link the domain in the store listing.
- Enter the privacy policy URL (`website/privacy.html` on the final domain) and the support URL.
