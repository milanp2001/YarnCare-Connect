# YarnCare Connect

A student prototype for ATW306 Advanced Tech: Work-Integrated Learning (Group A).

YarnCare Connect helps a patient or family member who arrives at a hospital or medical centre without an appointment and speaks an Aboriginal language that staff do not understand. The patient or family enters details. A human interpreter listens to the patient's own words and writes an English record. Staff then read the record, labelled as interpreter-written.

**The app does not translate, diagnose or decide how urgent a case is. It uses no AI speech recognition.**

## Status

This is a prototype built for a university assessment. It has not been tested with real patients, interpreters or health services, and it is not culturally safe or community-approved. Do not use it with real patient information.

| Part | Status |
| --- | --- |
| Backend (FastAPI, SQLite): roles, requests, audio storage, interpreter records, deletion, audit log | Built, with automated tests |
| Flutter app: sign-in, patient request form and request list | Built |
| Flutter app: audio recording, interpreter screen, staff screen | Not built yet |

## Folders

- `backend/`: Python FastAPI service and tests
- `app/`: Flutter app for Android and web

## Run the backend

```bash
cd backend
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
python -m pytest
uvicorn main:app --reload
```

Then open http://127.0.0.1:8000/docs.

## Run the app

```bash
cd app
flutter pub get
flutter test
flutter run -d chrome
```

On an Android emulator the app calls the backend at `10.0.2.2:8000`. On a real phone, enter your computer's address on the sign-in screen.

## Known prototype limits

- Interpreter and staff accounts use a fixed demo invite code.
- Sessions do not expire, and there is no HTTPS.
- Audio is not encrypted on disk.
- Browser access is open to all origins.
- The urgent-word check is a short keyword list and can miss phrases.

## Team

Milan Ambalal Patel, Vishal Narendrakumar Patel, Meet Kiritbhai Satasiya and Urvikbhai Patel. Learning facilitator: Ejoe Tso.
