# Kisaan Saathi — Voice-First Farming Assistant Prototype

A voice-first AI agricultural assistant designed for small and marginal farmers in rural Bihar, featuring multilingual voice interactions in regional dialects, real-time transcription, contextual follow-up questioning, crop disease leaf screening, and automated agricultural advisory.

## Project Overview

Kisaan Saathi addresses the accessibility barriers of conventional agritech applications by eliminating text-heavy forms, complex navigation hierarchies, and OTP logins. Built specifically for rural farmers in Bihar, the platform provides an intuitive, voice-driven interface supporting Hindi, regional dialects (Bhojpuri, Magahi, Maithili), and English. Farmers can speak naturally—including bilingual and code-mixed phrasing—to query market prices, weather advisories, crop disease solutions, and government welfare schemes.

## Key Features

- **Voice-First User Experience**:
  - Centralized, zero-friction microphone interface with visual listening feedback (`सुन रहा हूँ... / Listening...`).
  - Multilingual dialect support: **हिंदी (Hindi)**, **भोजपुरी (Bhojpuri)**, **मगही (Magahi)**, **मैथिली (Maithili)**, and **English**.
  - Code-mixed speech comprehension (e.g., *"Mere crop mein disease lag gaya hai"*).
  - Live transcript projection (`आपने पूछा: "..."`) for clear user confirmation.
- **Contextual Intelligence & Follow-Up Reasoning**:
  - Automatic classification across core farming intents: `CROP_DISEASE`, `WEATHER`, `IRRIGATION`, `MANDI_PRICES`, and `GOVT_SCHEMES`.
  - Proactive clarification: Prompts users with follow-up questions when necessary variables (crop stage, location, symptoms) are missing.
  - Multi-turn conversation memory retaining context across interactions.
- **Multimodal Crop Doctor**:
  - In-chat leaf photo upload and camera integration for instant visual disease screening.
  - Generates symptom analysis and actionable organic/chemical treatment advice.
- **Spoken Audio Output & Playback Controls**:
  - Full Text-to-Speech (TTS) narration with toggleable playback and adjustable speed rates (`0.8x / 1.0x`).
- **Feature Showcase Drawer**:
  - Quick voice-accessible cards for AI Farm Brain, Weather & Spray Alerts, Mandi Prices, Government Schemes (PM-KISAN & Bihar BRFSY), and Crop Passport Traceability.
- **Fail-Safe & Noise Handling**:
  - Conservative intent confidence thresholds that prompt users for clarification rather than hallucinating answers on noisy agricultural audio.
  - Graceful fallback mode supporting full offline interactive demonstrations when external AI services are unconfigured.

## System Architecture

```
                 ┌──────────────────────────────────────────────┐
                 │       Kisaan Saathi Client (Flutter)         │
                 │   - Voice Capture (Web Speech / STT)         │
                 │   - Multilingual TTS Audio Engine            │
                 │   - Leaf Photo Diagnostics UI                │
                 └──────────────────────┬───────────────────────┘
                                        │  HTTP / REST
                                        ▼
                 ┌──────────────────────────────────────────────┐
                 │       Dart Backend Server (bin/server.dart)  │
                 │   - Static Asset Delivery                    │
                 │   - Intent Classification & Prompt Engine    │
                 │   - Session Memory & State Management        │
                 └──────────────┬───────────────────────────────┘
                                │
               ┌────────────────┴────────────────┐
               ▼                                 ▼
┌─────────────────────────────┐   ┌─────────────────────────────┐
│      Google Gemini API      │   │    Open-Meteo Weather API   │
│  (NLP, Vision & Advisory)   │   │  (Hyperlocal Bihar Forecast)│
└─────────────────────────────┘   └─────────────────────────────┘
```

## API Specifications

- `GET /api/health`: Service health status check, verifying uptime and AI configuration states.
- `GET /api/demo-features`: Retrieves localized Bihar demo service modules, weather alerts, and agricultural indices.
- `POST /api/voice-turn`: Primary dialogue endpoint processing multi-turn voice/text inputs with conversation history and intent evaluation.
- `POST /api/crop-photo`: Multimodal image diagnostic endpoint analyzing uploaded crop leaf photographs.

## Technology Stack

- **Client Platform**: Flutter (Web & Android)
- **Backend Service**: Native Dart HTTP Server
- **AI & Vision Engine**: Google Gemini API (`gemini-3.1-flash-lite` & Gemini Vision)
- **Speech Processing**: Web Speech API, `speech_to_text`, `flutter_tts`
- **Weather Grounding**: Open-Meteo Free Weather API
- **Design System**: Kisaan Saathi Agriculture Palette (`#0D2818`, `#1B8A44`, `#F8FAF8`)
- **Containerization & Deployment**: Docker, Render Cloud Platform

## Directory Structure

```
├── android/                   # Native Android wrapper and manifest configurations
├── bin/
│   └── server.dart           # Production Dart HTTP server and REST API routes
├── lib/                       # Core Flutter application source code
│   ├── config/               # App themes, constants, and localization strings
│   ├── models/               # Dialogue turns, intent models, and diagnostic payloads
│   ├── services/             # Speech recognition, TTS, and HTTP communication layers
│   └── ui/                   # Voice-first interactive screens, drawers, and photo modals
├── test/                      # Unit and widget test specifications
├── web/                       # Flutter Web index, manifests, and audio helpers
├── Dockerfile                 # Multi-stage production container build definition
├── pubspec.yaml               # Flutter & Dart dependencies and asset declarations
├── render.yaml                # Render cloud deployment specifications
└── README.md                  # Project documentation
```
