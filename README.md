# Karots Suite Onboard

The setup team's own app for Karots Suite (Android, Linux and Windows): one catalogue for every
kind of shop, fed by pulling the shops already running the Suite, used to set up new
shops and to add to or change running ones as their system user.

- **Shops:** a profile per shop (address on Tailscale or the shop's Wi-Fi, kind of shop).
  Connect signs in as the system user; the hourly PIN is worked out from the support
  secret. Pull reads products, packs, suppliers, plugins, categories, units, Product Plus
  fields, Alternatives and the AI Assistant's settings.
- **Review:** what a pull found that the catalogue hasn't got: accept, fix or drop.
  Known products (any barcode, or the same name) are skipped.
- **Catalogue:** search, filter by kind of shop, edit. **New from the Karots catalogue** (☁ on the Catalogue
  page) reads the catalogue published online (the catalogue repo's Publish) and offers only the products you
  haven't got (same words = already here, the catalogue's own rule); you untick any you don't want and press Add.
  Nothing you have is ever changed. Builds get the address from the suite's `.env` (`make`), GitHub's builds from
  the repo secret `KAROTS_CATALOGUE_URL`; without it the button isn't there.
  **Sync with the Catalogue app** (⇄ on the Catalogue page; the catalogue repo's `make app`, by IP / Tailscale and
  its PIN) shows four ticked lists, and nothing moves without a tick: the catalogue's **fixes** to your products
  (old → new), **your own products** not in the catalogue (move them there, with their selling price and barcodes),
  your **selling prices and barcodes** to send (never a cost), and the catalogue's prices / barcodes for products
  that have none. Prices and barcodes stay between Onboard and the Catalogue app: shops never get them.
- **A shop's products:** new (from the catalogue or typed), or changes to one it has:
  supplier (the shop's, the catalogue's, a new one or none), prices, packs, extra
  barcodes, custom fields, and old stock (none, one batch, or several batches each with
  expiry and prices). Old stock goes in through stock intake: no bill, no money.
  Offline, work waits and is pushed later.
- **Every field reads from a photo** (Android camera; Linux: a picture file with
  `tesseract` installed); barcodes scan on Android.
- **AI Identify:** connected, the shop's own AI Assistant answers with its settings and
  key; offline, the same prompt is built here to copy into a chatbot.
- **Duplicates:** in the catalogue, or inside a connected shop (the Suite's own merge).
- **Alternatives:** see a shop's groups, make one, or copy one from another shop.
- **Export sheets:** products (with custom fields) and suppliers in the Suite's import format.

## First run

The app has its own install ID, **3EE0E57C** (shown on the lock), and opens with that
ID's hourly code, like a shop's system user or the Demo Room: from the PIN app, or
`make support-pin ID=3EE0E57C` in Karots Suite. Nothing to set up first. Then add the
support secret(s) under the key icon on Shops: they stay in this device's secure storage
and are never in a backup or a sync. To move them, use the share icon there (Send to
another device): a copy sealed with a passphrase (AES-256-GCM, PBKDF2), which the other
device opens with Add from another device. For 24 hours after the code, the device's own lock
opens the app too: Android's fingerprint / PIN / pattern, Windows Hello (needs a Windows PIN), or
on Linux the user's password through polkit (any desktop with a polkit agent; without one, the code).

The app carries only its ID's seed (`lib/lock/app_identity.dart`), never the secret.

## Suppliers and Quick add

- **Supplier lists:** Suppliers → a supplier → Download template (the standard CSV:
  name, barcode, extra_barcodes, unit, price, packs, plus any extra columns as details) →
  Import list. Products the catalogue has get their gaps filled and that supplier; new ones
  wait in Review. A product has one usual supplier, or none; no cost is kept (it's typed
  at the shop).
- **Quick add** (a shop's first action): scan or search, cost / price / quantity / expiry,
  next. It brings the product's supplier and unit into the shop when they're missing.

## Families (sizes, colours, models)

Onboard and Karots Shelf make a shop's product families as the Suite's back office does (the Suite's
VAR rules; VAR-24 lets Shelf in). Each variant is a product of its own in the shop.

- **New family** (on a connected shop): name, category, unit, prices, an optional family barcode (one code
  the maker prints for every variant), then levels (Size, Colour…) and their values. From the second level,
  **Different for one …?** lets one value of the level before leave a shared value out or have its own (the
  iPhone has Gold, not Blue). The list below shows every variant it will make. They're made at once, so the
  shop has to be in reach.
- **Edit family** (on a family in Products in this shop, or a variant's page): name, prices, barcode, and
  values or levels added (a new level's first value is what the variants there now have). Removing a value
  or a level is on the PC.
- **Products in this shop** folds a family into one card; a variant's page says whose it is, keeps its name,
  category, unit, supplier and warranty the family's, and offers **Follow the family price** when it has its own.
- **Quick add**: a family's barcode asks which one.
- The shop's families come with each pull, in the shop's snapshot: nothing new in the app's database, so an
  update keeps everything as it was. A Suite from before families gives none, and the rest works as before.

## Typing prices

- **Markup ×** (Onboard and Shelf): cost × markup = selling price; type the selling price and the
  markup follows (the same rules as the Suite's product form). With no cost typed, markup and selling price
  work the cost out (selling ÷ markup), in either order. Nothing about it is saved. Commas and spaces in a price are ignored.
- **÷ how many** (Onboard and Shelf, optional): a box's printed cost and price ÷ the pieces in it
  give one piece's (both to 2 decimals). Quantity is never touched and no Pack is made.
- **Cost code** (Onboard only): some shops write costs as letters (0 = i or x, 1 = r …). Fill the
  shop's cheat sheet in once under **Edit shop → Cost code**; every cost box at that shop then takes
  the letters: each one turns into its digit as it's typed, so the box shows `230` and the
  letters typed (`ESX`) show under it to check against the goods. Only the number is saved. The code travels with
  team sync and backups; Shelf never sees it.

## Team, backup and sync

- **Team:** devices that join one team key keep the same catalogue, suppliers and shops
  by themselves on the same Wi-Fi (every 2 minutes and soon after a change, while open). The first sync after the app opens
  sends everything; after that only what changed travels.
- **Backup:** export a file of everything but the secrets; importing merges it.
- **Sync with a device:** one-off, by address and a 6-digit code.
- While connected to a shop, the app pulls it every 2 minutes and after each push.

## Build

    make                 # both APKs + both Linux apps → dist/ (one at a time; see the Makefile)
    make apk             # dist/karots-onboard.apk, dist/karots-shelf.apk
    make linux           # dist/linux/karots-onboard/, karots-shelf/ (+ .tar.gz)
    make install-linux   # both in this PC's app menu with their icons (Wayland needs the launcher)

Releases: GitHub → Actions → **Publish apps** → Run workflow (Shelf, Onboard or both) builds Android, Windows and
Linux, bumps the build number and uploads them to R2 with `latest.json`; the apps update from it and Karots Suite's
Get Karots Shelf card links it (secrets listed at the top of `.github/workflows/publish.yml`). Karots Shelf on a desktop is built with `KS_SHELF=1` and
`-t lib/main_shelf.dart`: its own name, id, green icon and data folder, so both live on one PC.

The same code builds a second Android app, **Karots Suite Shelf** (home screen: Karots Shelf), for a
shop's own staff: one shop, signed in with their own phone number and PIN, no catalogue
(`lib/shelf/`, `isShelf` in `lib/flavor.dart`). Android needs `--flavor`; Linux and Windows need `KS_SHELF=1` for Shelf (above). Windows: no camera or photo reading (a USB scanner types barcodes in).

## Tests

    flutter test
    LIVE_SUITE=http://localhost:3000 flutter test test/live_test.dart   # a dev Suite with every plugin
    SHOTS=/some/dir flutter test test/shots_test.dart                   # screen pictures, light and dark

The Suite side: `GET /api/v1/admin/products/packs` and `?ids=1` on the products export
(Karots Suite, 2026-11-08). Prompts in `lib/ai/prompts.dart` mirror the Suite's AI
Assistant; copy them over when those change.
