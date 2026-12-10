# School Library Management System

## Run in Chrome

```powershell
flutter pub get
flutter analyze
flutter test
flutter run -d chrome
```

## Owner/Admin login

Start the FastAPI service from `backend.app` before signing in:

```powershell
Set-Location ..\backend.app
.\venv\Scripts\python.exe -m uvicorn main:app --reload --host 127.0.0.1 --port 8001
```

Use the normal email-and-password login form. The backend checks the account's
current role and active status; no Admin account-type selection is needed.
Bootstrap creates the initial Owner/Admin only when the configured email is
not already registered and does not reset an existing Owner/Admin password.
The private `backend.app/.env` file is Git-ignored. Retrieve a temporary
password locally from that file, then change it in the signed-in profile using
the current password.

The Flutter client's default API address is `http://127.0.0.1:8001`. Override it
when launching Flutter with
`--dart-define=LIBRARY_API_BASE_URL=http://host:port` if needed.

Registration accepts Student or Librarian accounts with normal email addresses.
Students can sign in after registration; Librarian accounts remain blocked until
an Owner/Admin approves the existing librarian access request.

Password recovery does not use email verification. Users submit a request from
Forgot Password; an Owner/Admin reviews it and gives the user a one-time reset
token through a trusted channel. The token expires after 30 minutes and can be
used once. SMTP settings are optional for outbound notification emails only;
they are not required for registration, login, or password recovery.

Backend login, role verification, account status checks, and authenticated
password changes are connected. Book, category, borrowing, and user-management
dashboard records remain demo data and are not saved to the backend yet.

The demo supports image selection for profile photos and book covers, plus PDF
selection and online viewing. Selected files are held in frontend memory only;
they are not uploaded to the FastAPI backend or persisted after the demo
session. Connect authenticated upload and storage endpoints before relying on
them in production.
