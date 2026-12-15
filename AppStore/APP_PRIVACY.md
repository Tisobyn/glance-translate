# App Store Connect answers

Copy these into App Store Connect. They match `PRIVACY.md`.

## App Privacy ("nutrition label")

- **Do you or your third-party partners collect data from this app?** No.
- Result: **Data Not Collected.**

Why: the app has no account, no server and no analytics, and it contains no third-party SDKs. Text goes only to the engine the user picks, with the user's own key, and the developer never receives it. If App Review asks, the answer is in `PRIVACY.md` and in the review notes.

## Age rating

Answer **None** to every question (violence, sexual content, profanity, horror, gambling, medical, alcohol and drugs, contests).
Answer **No** to unrestricted web access and user-generated content.
Result: **4+**.

Apple added new age rating questions. They must be answered by **12 January 2027**. Answer "None" or "No" to the new ones too.

## Other fields

| Field | Value |
| --- | --- |
| Price | USD 4.99 (tier 5) |
| Category | Productivity, secondary Utilities |
| Content rights | You own it or have the rights. No third-party content. |
| Export compliance | Uses only standard encryption (HTTPS). `ITSAppUsesNonExemptEncryption` is already `NO` in `Info.plist`. |
| Copyright | 2026 Yermek Sabyrzhan |
| Support URL | https://github.com/Tisobyn/glance-translate/issues |
| Privacy URL | https://github.com/Tisobyn/glance-translate/blob/main/PRIVACY.md |
| Review contact | Yermek Sabyrzhan, yermek.sabyrzhan@gmail.com |
| Sign-in required | No. No demo account needed. |
