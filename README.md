# Homeroll (formerly Ghar Hisab)

Track milk, maid, water cans, newspaper and dhobi dues. You tap once a day, and the app gives an exact bill at month end. It works fully offline, needs no login, and has Telugu, Hindi and English.

## Run it

1. Install Flutter (3.27 or newer): https://docs.flutter.dev/get-started/install
2. In this folder, generate the Android/iOS platform files (your existing files are kept):
   ```
   flutter create --org com.yourname --project-name ghar_hisab --platforms android,ios .
   ```
3. Get packages and run the tests:
   ```
   flutter pub get
   flutter test
   ```
4. Connect an Android phone (USB debugging on) and run:
   ```
   flutter run
   ```

## What works in v0.1

- Onboarding: choose language, then pick the helpers who come to your home.
- **Today:** total due so far, one card per helper.
  - Milk/water: +/− quantity, Skip, Came
  - Maid/cook: Came, Absent, ⋮ menu for Half day, Paid leave, Holiday
  - Dhobi: Given / Returned pieces, with the pending count
  - Newspaper: fixed monthly amount
  - Every change shows "Saved" with Undo
- **"As usual" default:** days you don't touch count as normal days. A weekly off is automatic.
- **Helper page:** a month calendar (tap any past day to change it, add a quantity or note, or reset it), the month summary, advances (swipe left to delete) and earlier months.
- **Bills:** month-end bill for each helper as a branded picture card, sent on WhatsApp (straight to the helper's chat when their number is saved). Payments are recorded with "I paid".
- **Bill period per helper:** "Bill starts on day" (1–28, default 1) in the helper form. Start day 10 means the bill runs from the 10th to the 9th of the next month. Totals, advances, payments, the Bills list, the bill screen and the WhatsApp message all follow the period (for example "10 Nov – 9 Dec"). Payments are stored under the month the period starts in.
- **Price changes:** when a rate, salary or fixed amount is edited, the app asks from which date. Earlier days keep the old price, so past bills don't change, and the bill shows one line per price.
- **Paid on delivery:** a per-helper switch for milk or water paid daily. Each day they come counts as paid, and a day can be marked "not paid yet". Payments for every other helper go through "I paid".
- **Select days on the calendar:** tap the first day, then the last day, then choose what happened (on the helper page or the Calendar tab).
- **Names follow the language:** helpers picked from the setup list show their names in the app language; typed names stay as typed.
- **Balances carry forward:** an unpaid bill moves into the next one as "earlier unpaid", and an overpayment becomes credit that reduces the next bill. The Today total includes everything still owed, including helpers who have stopped coming. If an old balance was paid outside the app, "Earlier amount already paid?" clears it.
- **Stopped coming / started again** (helper page ⋮ menu): set the last day they worked. Later days are never counted, but the history and money owed stay. When they come back, the days they were away are marked as not coming.
- **Bonus / extras** (helper page): add a one-off amount to the bill with a note, for example a Diwali bonus or 2 curd packets. It appears as its own line on the bill and the WhatsApp card.
- **Whole rupees** (Settings, on by default): bills round to the nearest rupee.
- **Which days they come** (helper form, staff and milk/water): tap the weekdays, e.g. maid Mon/Tue/Thu/Sun or water Mon/Thu. Other days are off: no salary cut, nothing charged, never "absent". This replaces the single weekly off (old settings are kept).
- **Day sheet** (tap a calendar day): big coloured choices (came, didn't come, half day, leave, holiday), the quantity with − / +, and "back to as usual".
- **Weekly off is protected:** a weekly-off day can only be "came on the off day" or off, never absent, so salary is never cut for it.
- **Backup reminder:** after 14 days without a backup, a banner on Today offers "Back up now" or "Later" (hidden for a week).
- **App lock** (Settings): uses the phone's fingerprint, face or screen PIN. The app locks again after a minute in the background. With the lock on, the home-screen widget hides amounts.
- **Simpler flows (Phase 1):**
  - Adding a helper asks "since when do they come?" (the 1st of this month by default). The rate can be left empty and added later.
  - A first rate always applies from the start date.
  - Rate changes use their own 3-step screen (new amount, from when, a confirmation sentence), with a rate history where a mistake can be removed.
  - One "I paid" flow replaces Advance, Paid today and Mark paid.
  - "Several days" is a step-by-step flow: first day, last day, who, what, confirm, with "mistake, remove it".
- **Two versions (Phase 2):** setup asks for **Simple** (elder-friendly: 3 big tabs, one big came/didn't-come button per helper, one total) or **Full** (calendar, reports, every option). You can switch any time in Settings; the data is shared. Rarely used settings are under "More settings".
- **Voice (Phase 3)**, with two switches in Settings (on by default in Simple, off in Full):
  - **Read aloud:** confirmations are spoken automatically, and 🔊 reads the totals.
  - **Speak to tell:** 🎤 understands things like "పనిమనిషి ఈరోజు రాలేదు", "పాలు రెండు లీటర్లు", "పనిమనిషికి ఐదు వందలు ఇచ్చాను" and "ఎంత ఇవ్వాలి?", shows what it understood and saves only after "సరే". The first use explains that speech goes through the phone's speech service and asks for consent.
  - **Add a helper by voice:** guided, one question at a time (name, what kind, rate or "later", confirm).
- **Grocery list** (the "🛒 Grocery list" button on Today, next to "+ Add an expense", in both versions): it opens straight onto about 100 items in 8 groups, all on one page (tap a group to jump to it). Search works in any language or in English letters ("kandi", "panchadara"), and the mic adds items by voice ("కందిపప్పు ఒక కేజీ, నూనె రెండు ప్యాకెట్లు"). The list is shared as a picture card plus the text. The items come with pictures, in Telugu, Hindi and English. Tap an item and pick a quick amount (½ kg, 200 g, 1 packet…) or type your own ("1 చిన్న ప్యాకెట్"). Items you type are remembered. Send the list on WhatsApp (to the shop's number if saved, otherwise choose who to send it to), have it read aloud, or repeat the last one with "same as last time". Add the bill later: just the total, or each item's price. An unpaid bill joins "how much to pay", and every grocery bill counts in that month's spending in Reports. Lists are in the backup (version 3).
- **Easier forms:** amounts (rate, salary, monthly amount) have their own big ₹ box with a question. The bill start day is picked from a big date grid. Save stays fixed at the bottom, and every screen keeps clear of the phone's navigation bar.
- **Work and person:** adding a helper starts with "What work?" (big picture tiles: milk, maid, cook, water, newspaper, ironing, driver, flowers, other) and an optional person's name. Cards show the work in big letters with the person under it ("పాలు / రమేష్"), so two milkmen are easy to tell apart, and voice understands the person's name ("సురేష్ ఈరోజు రాలేదు").
- **Mic in name boxes:** the work and person's name fields have a mic; speech is written in the app language.
- **Simple ⇄ Full switch:** a small "⇄" button next to Settings on Today.
- **Came / didn't come:** Simple cards have two clear buttons (the chosen one is filled). Read-aloud says the person's name: "సురేష్ వచ్చారు".
- **Greeting:** "శుభోదయం / నమస్కారం / శుభ సాయంత్రం, <name>" by time of day, spoken once a day when read-aloud is on. The name is asked once on Today and can be changed in Settings.
- **Monthly bills** (helper page): every month's bill, the dates and amounts paid, and what is still left.
- **Pay by UPI from "I paid":** if the helper has a UPI ID, "Pay now in a UPI app" opens GPay/PhonePe/Paytm with the amount filled in, then asks whether it went through.
- **Grocery and vegetable lists:** the 🛒 button opens your saved lists, with "New grocery list" and "New vegetable list" (vegetables, leafy greens, fruits: about 40 items).
- **Since when:** tapping it on the helper page opens a calendar straight away.
- **₹0 repair:** a ₹0 starting price followed by a later price is treated as "price not known yet"; the first price covers the earlier days too (fixed on existing data at start-up).
- **Pictures:** every helper shows a picture for its work (🥛 🧹 💧 📰 👕), using the phone's own emoji.
- **"Not needed, remove":** a helper that was added but never given a rate has this button on its Today card. It's deleted if nothing was ever paid, otherwise stopped so the history stays.
- **Today shows the price:** each milk/water/maid card shows what today adds (₹).
- Salary rule: daily rate = salary ÷ days in the bill period (the calendar month for start day 1). Absences beyond the paid leaves are deducted, and a half day counts as 0.5.
- **Daily reminder** (Settings): off until you turn it on, which is when Android asks for notification permission. The default time is 8:30 PM. The message is in the app language ("Mark today's entries? Tap to open"), and tapping it opens the Today screen. It is re-armed after a restart, a clock or timezone change, and a language change. Scheduling is inexact, so no exact-alarm permission is needed.
- **Home-screen widget** (Android): "Ghar Hisab · Today", the total due, and up to 4 helpers as buttons. A tap toggles came/skipped (deliveries) or present/absent (staff) without opening the app. The widget updates after every change in the app and just after midnight, and works in light and dark mode.
- **Calendar:** one month view for all helpers. Each day shows what it cost, with coloured dots for anything unusual. Tap a day for the details, and go back to any earlier month.
- **Bills:** pay by **UPI** (any UPI app opens with the amount filled in, then you confirm it was paid), and send the WhatsApp message in Telugu, Hindi or English.
- **Expenses** ("+ Add an expense" on Today; a big "➕ Write an expense" in Simple): type the amount, say it ("petrol 500", "పెట్రోల్ ఐదు వందలు", "बिजली बिल 1240"), or take a photo of the bill. Pick one of 13 kinds (electricity, gas, petrol, rent, mobile/net, medicines, school, travel, eating out, festivals/gifts, repairs, EMI/insurance, other), cash or UPI, a date and a note. Expenses count in the month's spending (budget bar and Reports) but not in "total to give", which stays what you owe helpers.
- **Monthly bills:** electricity, rent, internet and so on, due on a day of the month, or every N days (gas cylinder). Bills due within a week show on Today with a "Paid" button. It asks the real amount, writes it as an expense, and can be undone.
- **Bills or expenses:** a bill is something that comes again (it reminds you, or for a fixed amount like rent or an EMI, "Write it for me" writes the expense on the due day). An expense is what was spent. Paying a bill writes its expense. The old "Same every month" switch on expenses moved into bills (existing ones are moved over once; rent in both places is kept as the bill only, with a note on Today). Picking a kind in Add expense shows your bills of that kind ("This one" pays it) or offers to make one.
- **Several bills of one kind:** a second Electricity (or gas, rent…) bill must have a name (tap Home, Parents' house, Shop…; gas by company), optionally with the last digits of the number on the bill. They're grouped in the list, share one notification and one "Paid…" row (tick each, its own amount), and Reports split the kind by bill. Look-alike old bills get a "name them" note.
- **Credit cards** (Payments › Monthly bills › Credit cards): bank, card name, last 4 digits only, bill day and pay-by day. On the bill day it asks for the total and minimum; reminders before the pay-by day; pay full, minimum or any amount (less than full warns about interest and stays due; the next bill closes it). "Do you write card purchases here?" decides whether the card payment counts as spending, so nothing is counted twice.
- **EMIs and loans:** home, car, bike, personal, gold, education, loan apps, and EMIs on a card. Auto-debit ones write themselves; others remind. Shows how many are paid and when the last one is, and stops after the last EMI. Card EMIs are shown but not added again (they're in the card's bill).
- **Payments tab** (was "Bills"): Helpers / Monthly bills / Expenses. In Simple, "🧾 Bills and expenses" on the accounts tab opens it.
- **Needs attention** (Today, both versions): one card with bills due in 3 days or late (**Paid**), helpers whose earlier bill isn't paid (**Pay**), and the smart nudges (dismissable). Shows up to 4 (3 in Simple), then "N more".
- **Next 7 days** (Today, Full): bills and helpers' pay days (the first day of each helper's bill), with dates and a total.
- **Reminders** (Settings): bills at 9 AM the day before (or on the day), and pay day at 9 AM for monthly helpers, as phone notifications. Each can be switched off. Permission is asked the first time there is something to remind about. Scheduled on the phone; nothing goes online.
- **What if…?** (Reports): try a raise or a new rate, more or less milk, hiring someone, a new monthly cost, a one-time purchase, or spending less on groceries. Shows the difference per month and per year, the budget left, and by kind. Compared with the last full month (or today's usual costs for a new household). Nothing real changes.
- **Ask by voice** (Speak to tell): "How much did I spend this month?", "Who do I still have to pay?", "What's due this week?", in Telugu, Hindi and English. Read aloud; never changes anything.
- **One "＋ Add"** (Today, Full): a sheet with Expense, Monthly bill, I paid someone, Helper, Grocery list, Vegetable list, Several days, Speak to tell and What if…?
- **Part payments on bills:** Paid asks for this time's bill, then "Paid all" or "Paid part". A part-paid bill stays due with "₹640 left · ₹600 of ₹1,240 paid" and **Pay rest**. Each part is its own expense, so Reports and the budget stay right; deleting a part corrects what is left.
- **Deleted items (recycle bin):** deleting an expense, monthly bill, helper (with all their days, payments and prices) or grocery list moves it to Settings › More settings › Deleted items for 30 days, with Undo and **Bring back**. Older items are cleared when the app starts. Restoring a backup empties the bin.
- **Money in paise:** amounts are stored as whole paise, so totals never drift by a fraction of a paisa. Existing data is converted once on update (database version 14). Backups still use rupees.
- **Busy days on Today:** Needs attention shows the 2 most urgent rows with "See all ›"; the helpers come right after, so marking today stays on the first screen; Next 7 days is one swipeable row of date cards below them ("›" opens the list).
- **Contacts** (Helpers tab, and in ＋ Add): plumber, electrician, gas agency, doctor, grouped (Repairs, Health, Emergency, Other), with a call button that opens the phone's dialler. India's emergency numbers (112, 108, 100, 101) are always at the top; helpers with a phone number show too. In backups (version 5) and the bin.
- **Unpaid leave:** a day mark for staff that is always cut, even when paid leaves are left (Absent uses paid leaves first). Shown on the bill as its own line.
- **Bill explained in words:** under the bill, "How it's worked out" spells out the daily rate, which absences were covered by paid leaves and which were cut, unpaid leave, extras, advances and earlier balances. The shared WhatsApp picture stays short.
- **Society maintenance and Water bill:** their own kinds of monthly bill and expense.
- **My home** (Helpers tab, and in ＋ Add): appliances, documents, upkeep and contacts in one place.
  - **Appliances:** kind, brand, when bought, price, shop, warranty end (with a bar of time left), bill photo, and a service schedule (AC every 6 months, purifier every 3...). **Done** records a service or repair with its cost; costs are also written as Repairs expenses. "Spent on it so far" per appliance.
  - **Documents:** photos of the gas book, rent agreement, insurance... kept inside the app (not the gallery), behind the app lock, with an optional renewal date.
  - Services due within a week, warranties ending within 30 days and renewals within 14 days show in Needs attention and Next 7 days, and as 9 AM reminders (Settings: My home reminders).
- **Per visit pay** (gardener, car wash): a pay type where each day they come is one visit; Today shows Came / Not today; the bill reads "8 visits × ₹300".
- **Same every month** (expenses): school van, tea money... written automatically on the 1st (🔁), changeable or stoppable.
- **Advance bigger than the bill:** the bill says "Nothing to give · ₹1,000 carried to next month", and Today shows "₹1,000 ahead".
- **To-dos** (＋ Add › To-do, My home › To-dos): "Book gas", "Pay school fees", with a day (Today, Tomorrow, This Sunday, a date or none), a reminder time and a repeat (week, month, 3 months). Done moves a repeating one to its next date; Undo. Today's show in Needs attention; the week's in Next 7 days.
- **Remind me by voice:** "Remind me to pay rent on the 5th", "రేపు గ్యాస్ బుక్ చేయాలని గుర్తు చెయ్యి", "कल सुबह 8 बजे गैस बुक करना याद दिलाना": understands today, tomorrow, the day after, weekdays, dates and times, then shows the to-do to check and save.
- **Category budgets** (Reports › Budgets, My home): a monthly limit for helpers, groceries or any kind of expense, with bars that turn amber at 80% and red when crossed. At 80% the kind shows in Needs attention (dismissable for the month); crossing it sends a notification.
- **Calendar with plans:** bills, pay days, services, warranty ends, renewals and to-dos are marked under their dates (always shown), the day panel lists them with Paid / Pay / Done / Open, and "Add a to-do on this day". The calendar now goes up to a year ahead.
- **Reports:** every helper (and groceries / vegetables / each kind of expense) has its own colour on every chart. The last 6 months are stacked bars (tap a month to open it). For any month: a ring chart, who got how much, and a table of days, bill, paid and left.
- **Marking a day shows the money:** after came / didn't come, the app shows and says how the total moved ("మొత్తం ₹80 తగ్గింది"), or that a paid leave doesn't cut the salary.
- **Design:** warm colours and large buttons. Noto Sans Telugu, Noto Sans Devanagari and Noto Sans are bundled so they work offline, with extra line spacing for Telugu and Hindi.
- **Large text mode** for elders (Settings).
- **Backup and restore** (Settings): "Backup now" saves everything (helpers, days, payments, grocery lists, expenses and monthly bills, and settings: language, your name, Simple/Full, voice, large text, whole rupees, reminder, shop number) to one JSON file and opens the share sheet, so you can save it to Google Drive, WhatsApp or Files. "Restore from backup" checks the file first, asks before replacing your data, and replaces everything in one step. If anything fails, your old data is kept. The app needs no internet, server or sign-in for this.
- Settings: language, large text, daily reminder, backup and privacy note.

## Standout features

- **Daily check-in** (card on Today while someone is still unmarked): the phone asks aloud about each helper ("సురేష్ ఈరోజు వచ్చారా?") and listens for yes / no in Telugu, Hindi or English, with big buttons too. Ends with a spoken summary and "mistake, remove it".
- **Smart nudges** (up to two on Today, each dismissable): didn't come 3+ days in a row; paid leaves used up; a rate went up in the last 6 months (with %); festival bonus two weeks before the day set in Settings (one tap adds one month's salary as a bonus); a grocery bill unpaid for a week.
- **Grocery price memory:** each item shows what it cost last time and before ("last time ₹160 · was ₹145"), and the bill's per-item price boxes suggest the last price.
- **Bill scanning:** a photo of the shop's bill (camera or gallery) is read on the phone by ML Kit's offline text model, and the grand total is filled in to check. The photo isn't kept. The library's internet and network-state permissions are removed in the manifest, so nothing is sent.

- **Dark mode:** follows the phone, or choose Like phone / Light / Dark in Settings. Every colour has a light and a dark value (`AppColors` in `lib/theme.dart`); cards shared as pictures always use the light palette (`LightColors`).
- **Monthly budget** (Settings): the total card on Today shows a bar and "₹X left of ₹Y this month" (or how much over).
- **Cash signature:** after "I paid", "Get their signature" lets the helper sign with a finger; the signature (trimmed to the ink) appears on the receipt card that is sent. Saved inside the app (`signatures/`), included in Android's backup.
- **Dhobi bundle photo:** after "Given", the app offers to photograph the clothes; after "Returned" it shows how many are still with the dhobi and the last bundle's photo to check against. The helper page shows the bundle photos (saved in `dhobi/`, included in Android's backup).
- **Widget 🎤:** the home-screen widget has a 🎤 button that opens the app straight on the daily check-in.
- **About** (Settings): version, privacy summary, disclaimer ("a personal record, not legal, tax or employment advice") and licences, including the bundled fonts' OFL. The full policy is `PRIVACY.md` (to publish on a web page before release; add a contact email).

## Security

- **Backup password:** "Backup now" (and sharing a weekly backup) offers to lock the file with a password: AES-256-GCM with a key from PBKDF2-SHA256 (60,000 rounds, random salt). Restore asks for it; a wrong password is refused. `lib/backup_crypto.dart`.
- **Recent apps:** with the app lock on, the window is marked secure (FLAG_SECURE): blank in recent apps, no screenshots.
- **Shared files:** card pictures and shared backups go to one `cache/cards/` folder, emptied of older files each time; the FileProvider covers only that folder.

## Brand

- **Name:** Homeroll. The name under the icon follows the phone's language (`res/values*/app_name.xml`).
- **Icon:** "home tick", a house whose door is a gold tick, on a saffron tile. An adaptive vector icon (`drawable/ic_launcher_foreground.xml`), a one-colour version for Android 13 themed icons, and PNGs for Android 7.
- **Launch:** the system launch screen (cream background, icon), then the app's splash (`lib/screens/splash_screen.dart`, about 1.4 s) with the name, the tagline "Your home's accounts. One tap a day." in the app language, and "Works offline · your data stays on your phone".
- **Package name:** still `com.gharhisab.ghar_hisab`; it changes with the release key, at the end.

## Automatic backups

- **Weekly backup file:** once a week, when the app opens, it saves a full backup inside the app and keeps the newest 5 (Settings → Backup → Weekly automatic backups: Restore or Share each one).
- **Android's own backup:** the database, the settings and those weekly files are included in the phone's Google backup (`res/xml/backup_rules.xml` and `data_extraction_rules.xml`). Flutter's unpacked files and caches are left out; without that, the backup went over Android's size limit and nothing was saved. Tested on an Android 15 emulator: back up, uninstall, reinstall and restore gave a byte-identical database and identical settings, and the app opened on the same Today screen.

## Release signing

Release builds use `android/key.properties` when it exists (see `android/key.properties.example` for how to create the upload key). Without it they fall back to the debug key, which is for testing only. Keep the `.jks` file and its passwords safe: every Play Store update must use the same key.

## Not built yet (next steps)

5. Pro purchase (`in_app_purchase`) and AdMob

## Code map

| File | What it does |
|---|---|
| `lib/models.dart` | Helper, DayEntry, Payment |
| `lib/billing.dart` | All bill maths (pure Dart, unit tested) |
| `lib/db.dart` | SQLite storage on the phone |
| `lib/app_state.dart` | App state (Provider) |
| `lib/strings.dart` | Telugu / Hindi / English text |
| `lib/screens/` | All screens |
| `lib/widget_sync.dart` | Widget content and tap logic (Dart side) |
| `android/.../TodayWidgetProvider.kt` | Draws the widget from saved strings |
| `android/.../TimeChangeReceiver.kt` | Re-arms the reminder on boot or a clock/timezone change |
| `lib/backup.dart` | Backup file format and validation |
| `test/` | Tests for bill maths, day amounts, UPI and backup/restore |

Fonts are under the SIL Open Font License (`assets/fonts/OFL.txt`).

Have a native speaker check the Telugu and Hindi text before release.
