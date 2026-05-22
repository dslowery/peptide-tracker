# Peptide Tracker PWA

## Deploy to GitHub Pages (5 minutes)

### Step 1 — Create a GitHub account
Go to https://github.com and sign up (free) if you don't have one.

### Step 2 — Create a new repository
1. Click the **+** icon → **New repository**
2. Name it: `peptide-tracker`
3. Set it to **Public**
4. Click **Create repository**

### Step 3 — Upload the files
1. On your new repo page, click **uploading an existing file**
2. Drag and drop ALL files from this folder (including the `icons/` folder)
3. Click **Commit changes**

### Step 4 — Enable GitHub Pages
1. Go to **Settings** → **Pages** (left sidebar)
2. Under "Source" select **Deploy from a branch**
3. Choose **main** branch, **/ (root)** folder
4. Click **Save**

### Step 5 — Wait ~2 minutes, then open your URL
Your app will be live at:
`https://YOUR-USERNAME.github.io/peptide-tracker/`

---

## Install on Android

1. Open the URL above in **Chrome** on your Android phone
2. Tap the **three-dot menu** (top right)
3. Tap **"Add to Home screen"**
4. Tap **"Install"**

The app will appear on your home screen with the gold syringe icon.
It works offline after the first load.

---

## Files in this package

```
index.html      — Main app
manifest.json   — PWA configuration
sw.js           — Service worker (offline support)
icons/          — App icons (all sizes)
README.md       — This file
```
