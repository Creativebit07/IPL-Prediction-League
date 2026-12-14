# IPL prediction league

A free version of the league:
- **GitHub Pages** shows the page.
- **Supabase** (free plan) stores the picks and enforces the rules.

Players need no account. Each player opens their own personal link once.

## What's in this folder

| File | What it is |
|---|---|
| `index.html`, `logic.js` | The app page |
| `config.js` | Your Supabase address and key (you fill this in) |
| `supabase-setup.sql` | Creates the database, the rules, the 12 players, the 74 IPL matches and 5 INTL test matches |
| `.nojekyll` | Tells GitHub Pages to serve the files as they are |

Nothing in these files is secret, so the GitHub repo can be public. The admin key and the players' personal links exist only inside your Supabase database.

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
