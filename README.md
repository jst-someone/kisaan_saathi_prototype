# Kisaan Saathi — Voice-First Farming Assistant Prototype (`kisaan_saathi_prototype`)

> **Build for Bharat (Round 2) — Flutter & Dart Voice-First AI Farming Assistant for Rural Bihar**

A lightweight, voice-first AI farming assistant designed for small and marginal farmers in rural India (initially targeting Bihar), supporting **Hindi, Bhojpuri, Magahi, Maithili, and English**, mixed Hindi-English speech, proactive follow-up questions, continuous conversation memory, and in-chat leaf photo diagnosis.

---

## Project Details & Key Capabilities

### 1. Problem & Target Users
* Rural farmers in Bihar frequently have limited typing comfort and speak regional dialects (**Hindi, Bhojpuri, Magahi, Maithili**) or mixed Hindi-English phrases (e.g., *"Mere crop mein disease lag gaya hai"*).
* Traditional agritech apps lock advice behind OTP logins, English/text forms, and fragmented multi-tab menus.

### 2. Core Voice-First Workflow (End-to-End)
1. **Zero-Friction Welcome & Language Selection:** Launches directly to a large central microphone button, plays a spoken welcome greeting, and lets users switch instantly among **हिंदी (Hindi)**, **भोजपुरी (Bhojpuri)**, **मगही (Magahi)**, **मैथिली (Maithili)**, and **English**.
2. **Voice Input & Transcript Visibility:** Tapping **बोलने के लिए दबाएं / Tap to Speak** activates a pulsing listening ring (`सुन रहा हूँ... / Listening...`), streams live speech text, and displays **`आपने पूछा: "..."` / `You asked: "..."`** right above the assistant's response.
3. **Intent Understanding & Follow-Up Questions:** Classifies farming intents (`CROP_DISEASE`, `WEATHER`, `IRRIGATION`, `MANDI_PRICES`, `GOVT_SCHEMES`), shows **`सोच रहा हूँ... / Thinking...`** while processing, and asks short follow-up questions when key context is missing (e.g., *"Aapke tamatar ke paudhe kitne din purane hain?"*).
4. **Spoken + Written Output & Photo Diagnosis:** Reads replies aloud via TTS with **Listen/Stop** and **`0.8x / 1.0x`** speed controls, maintains multi-turn context, and includes an inline **"पत्तों की फोटो भेजें / Send Leaf Photo"** button for crop disease screening.
5. **Main App Demo Features Drawer:** Provides quick voice-accessible cards for **AI Farm Brain**, **Weather & Spray Alerts**, **Mandi Prices**, **Crop Doctor**, **Government Schemes (PM-KISAN & Bihar BRFSY)**, and **Crop Passport Traceability**.
6. **Safety, Noise & Honest Fallback Handling:**
   * Never guesses on unclear audio (prompts *"Maaf kijiye, aapki baat samajh nahi aayi..."* / *"Sorry, I could not understand you clearly..."*), confirms borderline transcripts, warns on weak connectivity, and separates **Live AI** from **Demo Mode**.
   * Boots cleanly without `.env` or `GEMINI_API_KEY`, explicitly showing **`Gemini: key not set`** and **`key not set`** in Live mode without crashing.

---

## Architecture (`Flutter + Dart`)
* **Frontend (`lib/`):** Flutter Web & Android UI matching Kisaan Saathi's green/cream theme (`#0D2818`, `#1B8A44`, `#F8FAF8`), using `speech_to_text`, `flutter_tts`, `image_picker`, and `http`.
* **Backend (`bin/server.dart`):** Compiled native Dart HTTP server serving `build/web` static assets and REST endpoints on `0.0.0.0:$PORT`:
  * `GET / HEAD /api/health` — Returns service health and whether `GEMINI_API_KEY` is configured or `"key not set"`.
  * `GET /api/demo-features` — Returns localized Bihar demo service summaries (with live Open-Meteo weather when available).
  * `POST /api/voice-turn` — Handles multi-turn voice/text queries via Google Gemini (`gemini-3.1-flash-lite` with 404 model fallback), Open-Meteo weather grounding, or Demo Mode.
  * `POST /api/crop-photo` — Handles crop leaf image screening via Gemini Vision or Demo Mode.
* **Database:** Stateless / in-memory session history (zero external database setup required for Docker startup).

---

## Quick Start with Docker Compose (Local)

From the **repository root**:

```bash
docker compose up --build
```

Open **http://localhost:8080** in Chrome or Edge (recommended for Web Speech API microphone capture).

### Environment Variables (`.env`)
* Copy `../.env.example` to `../.env` and set `GEMINI_API_KEY=your_key` to enable **Live AI**.
* If omitted, the container still starts cleanly, displays **`Gemini: key not set`**, and supports full testing in **Demo Mode**.

---

## Deploy on Render (Docker Web Service)

1. Push your repository to **GitHub** (`.gitignore` excludes `.env`, `build/`, and `*.exe`).
2. In **Render Dashboard** $\rightarrow$ **New +** $\rightarrow$ **Blueprint** (or **Web Service** $\rightarrow$ Docker):
   * Whole-repo push uses root [`../render.yaml`](../render.yaml).
   * Subfolder-only push uses [`render.yaml`](render.yaml).
   * Health Check Path: `/api/health`.
3. Optionally set `GEMINI_API_KEY` in Render Environment Variables. Render serves over HTTPS so browser microphone access works out of the box.

---

## Testing & Verification

```powershell
cd kisaan_saathi_prototype
dart analyze bin/server.dart
flutter analyze
flutter test
```
