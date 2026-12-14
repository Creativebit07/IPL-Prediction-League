# IPL prediction league

A free version of the league:
- **GitHub Pages** shows the page.
- **Supabase** (free plan) stores the picks and enforces the rules.

Players need no account. Each player opens their own personal link once.

## What's in this folder

| File | What it is |
|---|---|
| `index.html`, `logic.js` | The app page |
| `manifest.webmanifest`, `icon.svg`, `icon-180.png`, `icon-192.png`, `icon-512.png` | App name and icon for "Add to Home Screen" |
| `config.js` | Your Supabase address and key (you fill this in) |
| `supabase-setup.sql` | Creates the database, the rules, the 12 players, the 74 IPL matches and 5 INTL test matches |
| `whatsapp-auto-setup.sql` | Optional: switches on automatic WhatsApp reminders (you fill in your WhatsApp details) |
| `.nojekyll` | Tells GitHub Pages to serve the files as they are |

Nothing in these files is secret, so the GitHub repo can be public. Once you fill in `whatsapp-auto-setup.sql`, though, it holds your WhatsApp access token: run it in Supabase, and **don't upload the filled-in copy to GitHub**. The admin key and the players' personal links exist only inside your Supabase database.

## One-time setup (about 15 minutes)

### 1. Create the database (Supabase)
1. Sign up at https://supabase.com. It's free and only you, the admin, need an account.
2. Click **New project**:
   - Name: `ipl-league`
   - Region: **Mumbai** (or the closest one)
   - Database password: anything; you won't need it for this app
   - If you see an option called **Data API**, leave it switched on.
3. When the project is ready, open **SQL Editor → New query**.
4. Paste the whole of `supabase-setup.sql` and press **Run**.
5. The result at the bottom shows **your admin key**. Copy it and keep it secret.
   - If you lose it, run this query to see it again: `select admin_key from league.settings;`

### 2. Connect the page to the database
1. In Supabase, find your **Project URL** (it looks like `https://abcdxyz.supabase.co`) and your **publishable key** (it starts with `sb_publishable_`). Both are under **Project Settings → API Keys**, or on the **Connect** button at the top of the project.
   - Older projects show an **anon public** key instead. That works too.
2. Open `config.js` and replace the two placeholder values with yours.

### 3. Publish on GitHub Pages
1. On GitHub, create a new repository, for example `ipl-league`. Make it **Public**, because GitHub Pages is free only for public repos.
2. Upload the files from this folder to the **top level** of the repo, not inside a subfolder. On the repo page, use **Add file → Upload files** and drag in all of them. If `.nojekyll` is hidden on your Mac, press Cmd-Shift-. in the file picker to show it.
3. Open **Settings → Pages**, and set **Source** to "Deploy from a branch", **Branch** to `main`, and the folder to `/ (root)`. Then press **Save**.
4. After a minute or two, the site is live at `https://<your-github-name>.github.io/ipl-league/`.

### 4. Sign in as admin and send the links
1. Open `https://<your-github-name>.github.io/ipl-league/?admin=<your admin key>`. The **Admin** tab appears.
2. Under **Paste the contact list**, paste one `Name, number` per line, then press **Save numbers**.
3. Press **Send link** next to each player. WhatsApp opens with their personal link already typed in, and you press send.
4. Share the plain site address in your WhatsApp group so everyone can see standings and results.
5. Ask players to add the league to their phone's home screen (the app shows them how). It then opens like an app and stays signed in.

## INTL test matches (India v Sri Lanka, December 2026)
The setup script also adds 5 international matches, so you can try the app before the IPL starts:

| Match | Date | Picks close (IST) | Venue |
|---|---|---|---|
| 2nd ODI | Wed 16 Dec | 2:00 PM | Bengaluru |
| 3rd ODI | Sat 19 Dec | 2:00 PM | Ahmedabad |
| 1st T20I | Tue 22 Dec | 7:00 PM | Rajkot |
| 2nd T20I | Thu 24 Dec | 7:00 PM | Cuttack |
| 3rd T20I | Sun 27 Dec | 7:00 PM | Pune |

- They appear in their own **INTL matches** section at the top of **Make picks**. They're ₹50 each.
- Under **Standings**, the **IPL 2027** / **INTL matches** buttons switch between the two standings. INTL money never mixes into the IPL balances.
- They're kept apart from the IPL schedule, which is unchanged.
- Delete them from **Admin → All matches** once the test is over. Running the setup script again would add them back.

## Automatic reminders (optional, about ₹0.12 a message)
Without this, reminders are tap-to-send from the Admin tab. With it, the league's own WhatsApp number messages anyone who hasn't picked, by itself: about **3 hours** before the cutoff, and again **45 minutes** before. Players who have already picked get nothing.

It uses Meta's official **WhatsApp Cloud API**, paid per message directly to Meta, with no middleman:
- **Cost:** about ₹0.115 per reminder plus 18% GST. Even if every player forgot every match, that's 12 × 2 × 79 ≈ 1,900 messages ≈ ₹260 for the season. Realistically it's well under ₹100.
- **Company:** not needed. For a small group like this, no business verification is required. Unverified accounts can message up to 250 people a day.

### What you need
- **A phone number that isn't on WhatsApp:** a spare SIM, or a new one. It becomes the league's WhatsApp sender. It must be able to receive one SMS or call for verification. Don't use your own number: once it's registered with the API, the WhatsApp app stops working on it.
- **A Facebook account,** to sign in to Meta's business tools.
- **A debit or credit card,** for Meta's per-message billing.

### Steps
1. **Create the Meta app.** Go to https://developers.facebook.com → **My Apps → Create app**. Choose the **Business** type (or the use case "Connect with customers through WhatsApp") and create or choose a business portfolio when asked. On the app's dashboard, add **WhatsApp**.
2. **Add your number.** In **WhatsApp → API Setup**, press **Add phone number**. Enter a display name such as "IPL League" and the spare number, then verify it with the code you receive. Copy the **Phone number ID** shown for it (a long number).
   - The API Setup page also offers a free **test number**. It can message up to 5 numbers you verify, which is handy for a dry run before you add the spare SIM.
3. **Add a payment method.** In **WhatsApp Manager** (https://business.facebook.com/wa/manage) → **Settings → Payment methods**, add your card.
4. **Create the message template.** In WhatsApp Manager → **Message templates → Create template**:
   - Category: **Utility**. Name: `pick_reminder`. Language: **English**.
   - Body, exactly with these four placeholders:
     ```
     Hi {{1}}, you haven't picked your team for {{2}} yet. Picks close at {{3}} IST. Make your pick here: {{4}} Good luck!
     ```
   - Sample values: `Akshay`, `Match 12: RCB v SRH`, `7:30 PM, 9 Apr`, `https://yourname.github.io/ipl-league/?p=abc123`.
   - Submit it. Approval usually takes from a few minutes to a day. If Meta files it as Marketing instead of Utility, it still works; each message just costs about ₹0.86.
5. **Get a permanent access token.** The token on API Setup expires after 24 hours, so make a permanent one:
   - Go to https://business.facebook.com → **Settings → Users → System users → Add**. Give it any name and the **Admin** role.
   - Choose **Assign assets**. Give it full control of your **app** and of your **WhatsApp account**.
   - Press **Generate token**. Pick your app, set expiry to **Never**, and tick `whatsapp_business_messaging` and `whatsapp_business_management`. Copy the token (it starts with `EAA`).
6. **Connect it to the league.** In Supabase → **SQL Editor**:
   1. Run the latest `supabase-setup.sql` (safe to rerun).
   2. Open `whatsapp-auto-setup.sql`, paste in your Phone number ID, your token and your GitHub Pages address, then run it.
   - If it complains about an extension, go to **Database → Extensions**, switch on **pg_net** and **pg_cron**, and run it again.
7. **Test, then switch on.** In the app's **Admin** tab, under **Automatic reminders**:
   1. Pick yourself and press **Send a test**. Within a minute the log shows **Sent** and the message arrives on your phone. If it shows **Failed**, the reason is shown under it; the usual ones are a template name or language that doesn't match, or a token without the two permissions.
   2. Press **Turn on**.
8. **Tell the group.** Post in your WhatsApp group that reminders will come from the league's number, and ask everyone to save it as a contact. WhatsApp expects people to agree to receive messages. Saved contacts also make links tappable and stop anyone reporting the number as spam, which could get it blocked.

**Changing the timing:** to remind at, say, 2 hours and 30 minutes before the cutoff, run `update league.wa_settings set first_before = '2 hours', last_before = '30 minutes';` in Supabase's SQL Editor.

**Stopping it:** press **Turn off** in the Admin tab. Nothing else is needed.

## Day to day
- **Reminders:** the Admin tab lists who hasn't picked for matches closing in the next 36 hours. Each **Remind on WhatsApp** button opens WhatsApp with the reminder already typed. **Send to group** prepares one message for the group.
- **Results:** after each match, choose the winner under **Set results**.
- **Playoffs:** set both teams under **Playoff teams** once they're known. Picks open only after that.
- **Backups:** press **Download a backup** at the bottom of the Admin tab every week or two.
- **Lost phone or leaked link:** press **New link** for that player and send them the new one. The old link stops working.

## Good to know
- The cutoff (3:30 PM or 7:30 PM IST) is checked by the database's clock. Changing the time on a phone doesn't get around it.
- Before the cutoff, players see only how many people have picked. Everyone's picks appear once the match locks.
- A player stays signed in on the browser where they opened their link. If they switch phones or browsers, they tap their link again.
- **Supabase free plan:** a project with no activity for 7 days is paused. During the IPL it's used daily, so that won't happen. Off-season, open the Supabase dashboard and press **Restore**; no data is lost.
- **Changing the page later:** edit the file on GitHub (or upload it again). The data in Supabase is untouched.
- **Updating the database rules later:** running `supabase-setup.sql` again is safe. It updates the functions and never wipes data or adds players back.
