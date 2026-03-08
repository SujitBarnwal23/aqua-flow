# Product Requirements Document (PRD)
**Project Name:** AquaFlow (Working Title)
**Document Version:** 1.0
**Target Platform:** iOS & Android (Mobile)

## 1. Executive Summary & Product Vision
Project AquaFlow aims to elevate the standard "water-sort" puzzle genre into a premium, tactile, and highly strategic mobile experience. By combining Dribbble-quality visual fidelity (fluid shaders, shared-element morphing) with a deterministic, solver-validated backend, the game shifts from a casual time-killer to a deeply replayable puzzle ecosystem.

The product differentiates itself through three core pillars:
1.  **High-Fidelity Aesthetics:** Fluid dynamics, premium UI transitions, and rich haptic feedback.
2.  **Deterministic Progression:** A generative backend creating infinite, solvable levels with configurable difficulty and modifier rollout.
3.  **Complex Mechanical Modifiers:** Strategic layers (e.g., hidden liquids, conditional locks) that transform standard logic puzzles into multi-dimensional challenges.

---

## 2. Core Gameplay Loop
The fundamental mechanics must be intuitive and frictionless:
1.  **Analyze:** Player evaluates glass bottles containing distinct layers of colored liquids.
2.  **Execute:** Player taps a source bottle and a destination bottle to transfer the top layer.
3.  **Ruleset Validation:** Transfers are only permitted if the destination bottle has sufficient volume and the receiving layer matches the poured color (or the bottle is empty).
4.  **Resolve:** The level is successfully cleared when all colors are perfectly isolated into distinct bottles.

---

## 3. Advanced Game Modifiers & Checkpoint Logic
To prevent player fatigue, the game will introduce advanced mechanics at strategic milestone levels (e.g., Level 50, Level 100). Modifier availability and allowed combinations are controlled by a versioned server-side configuration so product can adjust rollout without app updates.

### 3.1 The 5 Core Modifiers
* **Modifier 1: The Deep Sea (Hidden Layers)**
    * Only the top layer of liquid is visible. Lower layers are visually masked (e.g., frosted glass effect) and are revealed only when the layer immediately above them is removed.
* **Modifier 2: Oil & Water (Displacement)**
    * Introduces a dense, black "Oil" layer. When a standard color is poured *onto* Oil, the Oil immediately displaces it, floating to the top and acting as an active blocker.
* **Modifier 3: Frozen Flasks (Conditional Locks)**
    * Bottles are encased in ice, preventing any pouring in or out. They are unlocked only by completing a specific condition on the board (e.g., clearing 2 other colors first), accompanied by a 3D shattering animation.
* **Modifier 4: The Chameleon Layer (Time/Move Shifts)**
    * A glowing, unstable liquid layer that cycles through different colors every *X* moves, requiring precise timing or "filler" moves to capture the liquid at the correct state.
* **Modifier 5: Overflow Valves (Linked Bottles)**
    * Two separate bottles are connected via a pipe at their bases. Pouring liquid into Bottle A simultaneously fills Bottle B from the bottom up, forcing the player to manage two stacks at once.

### 3.2 The Feature Mixer
* **Example of Mixed Complexity (Level 250+):** A player may encounter **Hidden Layers** inside a **Frozen Flask** that is **Linked** to another bottle.

### 3.3 Modifier Rollout Configuration (Required)
```json
{
    "schema_version": "1.0",
    "unlock_levels": {
        "HIDDEN": 50,
        "OIL": 80,
        "FROZEN": 100,
        "CHAMELEON": 130,
        "OVERFLOW": 150
    },
    "mixing": {
        "enabled_level": 150,
        "max_modifiers": 3,
        "compatible_pairs": [
            ["HIDDEN", "FROZEN"],
            ["HIDDEN", "OVERFLOW"],
            ["FROZEN", "OVERFLOW"]
        ]
    }
}
```

---

## 4. Backend & Logical Layer
The backend must be robust, scalable, and capable of handling complex deterministic level generation while maintaining the "Flow State."

### 4.1 Generative Engine
* **Reverse-Simulation Algorithm:** Levels are dynamically created by starting with a "solved" state and executing *N* reverse-pours to create entropy.
* **Solvability Validation:** Every generated configuration must pass through a Breadth-First Search (BFS) or IDA* solver to guarantee at least one valid solution path before being served to the client.
* **Deterministic Output Contract:** The generator is the source of truth for level validity; AI suggestions are parameter-only.

### 4.2 Dynamic Difficulty Adjustment (DDA) - Post-Launch Track
* **Status:** Deferred for initial launch; core release uses deterministic difficulty presets and modifier rollout config.
* **Telemetry Tracking:** The client logs specific vectors: Time-to-first-move, total time, undo rate, reset rate, and optimal path deviation.
* **Future Profile Inference:** The backend may categorize players (e.g., Sprinter, Relaxer, Struggler) using rules + LLM-assisted inference.
* **Future Adaptive Response:** AI recommendations can tune entropy, color count, and modifier frequency; final level generation remains deterministic in Python service.
* **Constraint:** No custom ML model training in v1.

---

## 5. Functional Requirements
* **State Management:** Flawless "Undo/Redo" logic and move validation system to ensure 100% accuracy in puzzle states.
* **Difficulty Progression:** Deterministic difficulty levels controlled by server-side configuration.
* **Modifier Rollout Control:** Versioned config to define per-modifier unlock level and allowed combinations.
* **Meta-Game / Social:** Asynchronous "Ghost" progression where players compete against the global average move-count for a specific seed/level.
* **Procedural Tournaments:** A globally synced seed that generates identical modifier-heavy levels for all users weekly.
* **Economy:** Dual currency system (Soft currency for hints/undos; Hard currency for premium bottle skins and visual themes) with IAP only and no ads.

---

## 6. Non-Functional Requirements
* **Performance:** Stable 60 FPS on mid-tier devices (equivalent to an iPhone 11 or Samsung Galaxy S20).
* **Battery Optimization:** Automatic "Eco Mode" that throttles framerates to 30 FPS if device temperature rises or battery drops below 15%.
* **Offline Play:** Players must be able to play a cached buffer of at least 20 levels without an active internet connection.
* **Tactile Quality:** Deep integration with iOS Core Haptics and Android Vibration APIs. Every interaction (pour, UI click, ice-shatter) must have a distinct tactile response.

---

## 7. Final Architecture & Tech Stack (Unity/C# Excluded)

### 7.1 Mobile Client (iOS & Android)
* **Framework:** Flutter (Dart)
* **Game Runtime:** Flame (2D scenes, loop, input)
* **Animation/UI:** Rive (premium transitions, shared-element feel)
* **Rendering:** Flutter Impeller + custom shader effects for fluid visuals
* **State Management:** Riverpod (predictable game state + undo/redo)
* **Offline Storage:** Drift (SQLite) or Isar for cached levels (min 20)
* **Haptics:** iOS Core Haptics + Android Vibration APIs via Flutter plugins/platform channels

### 7.2 API & Core Backend
* **Runtime:** Node.js + TypeScript
* **Framework:** Fastify (or NestJS if stricter module structure preferred)
* **Auth:** Apple Sign-In, Google Sign-In, JWT session tokens
* **ORM:** Prisma
* **Primary API Style:** REST

### 7.3 Puzzle Logic Service
* **Runtime:** Python
* **Framework:** FastAPI
* **Responsibilities:**
  * Reverse-simulation level generation
  * BFS/IDA* solvability validation
  * Modifier composition rules (Hidden, Oil, Frozen, Chameleon, Overflow)
* **Design Rule:** Stateless service for horizontal scaling

### 7.4 AI Personalization Layer (Deferred/Post-Launch)
* **Approach:** Optional LLM API (GPT) orchestration after launch stabilization
* **Inputs:** Telemetry aggregates + recent session metadata
* **Outputs:** Suggested difficulty parameters (color count, bottle count, entropy target, modifier probability)
* **Guardrail:** Python logic service validates/constructs final playable level state

### 7.5 Data, Caching, Queueing
* **Database:** PostgreSQL (profiles, progress, economy, tournaments, ghost records)
* **Cache:** Redis (leaderboard, hot profile cache, pre-generated level queue)
* **Jobs/Queue:** BullMQ (telemetry aggregation, async pre-generation tasks)

### 7.6 Analytics, LiveOps, Remote Config
* **Analytics:** Firebase Analytics or Mixpanel
* **Payments:** StoreKit + Google Play Billing (IAP only; no ads)
* **Remote Config:** Feature flags and balancing knobs, including difficulty presets and modifier rollout thresholds

### 7.7 Infrastructure & Ops
* **Containerization:** Docker (all services)
* **Orchestration:** Start with Docker Compose; move to Kubernetes when scaling requires it
* **Observability:** Sentry + OpenTelemetry + centralized logs
* **Scalability Target:** Architecture ready for burst traffic at tournament reset windows

### 7.8 Technology Decision Note
* **Strictly Excluded:** Unity, C#
* **Three.js:** Optional only for future web companion/marketing experience; not required for mobile app delivery

---

## 8. Integrations & Scalability
* **Analytics:** Firebase Analytics or Mixpanel for tracking DDA signals and drop-offs.
* **Store Billing:** Native App Store/Google Play Billing APIs for IAP validation (no ads SDK integration).
* **Cloud Save:** REST API integration to sync player progress and ELO ratings via Google/Apple Sign-In.
* **Database Scaling:** PostgreSQL for persistent player profiles; Redis for high-speed caching of the daily leaderboard and the pre-generated level queue.
* **Concurrency:** Infrastructure must be designed horizontally to handle spikes of up to 50,000 Concurrent Users (CCU), particularly during tournament resets. The Python generation service must be stateless for dynamic Kubernetes pod scaling.

---

## 9. Constraints
* **Latency:** The level generator must return a validated level to the client in under 1.5 seconds, or rely on the Redis pre-computed queue.
* **Hardware Limits:** Define clear fallback animations (e.g., simple 2D fills instead of 3D shaders) for devices with less than 3GB of RAM to prevent memory leaks.
* **App Size:** The initial download payload from the app stores must remain under 150MB.

---

## 10. Development Phases & Milestones

| Phase | Focus Area | Key Deliverables |
| :--- | :--- | :--- |
| **Phase 1** | Discovery & Prototyping | Flutter + Flame rendering spikes; fluid shader feasibility; DB schema approval; Playable 1-bottle physical prototype. |
| **Phase 2** | Core Engine & Logic | Basic game loop implemented; Client communicating with Node.js backend; BFS/IDA* solver operational. |
| **Phase 3** | Visuals & Tactile UX | Implementation of UI Kit, shared-element transitions, particle effects, and haptic feedback mapping. |
| **Phase 4** | Advanced Modifiers | Delivery of the 5 core game modifiers and the checkpoint/mixing logic. |
| **Phase 5** | Deployment & Launch Readiness | CI/CD release gates, cloud infrastructure hardening, app store submission, and production rollout. |
| **Phase 6** | Meta-Game Systems | Cloud Saves, ghost progression, tournaments, and leaderboard operations. |
| **Phase 7** | Post-Launch Personalization (Optional) | Telemetry-driven DDA and GPT-assisted recommendation pipeline after launch KPIs stabilize. |

---

## 11. System Architecture Diagram

```mermaid
flowchart TB
    A[Flutter App\nFlame + Rive + Shaders + Haptics] --> B[API Gateway\nNode.js + TS + Fastify]
    A --> AN[Analytics SDK\nFirebase/Mixpanel]

    B --> C[(PostgreSQL)]
    B --> D[(Redis\nCache + Leaderboard + Level Queue)]
    B --> E[Job Queue\nBullMQ]
    E --> F[Telemetry/Level Workers\nNode.js]

    B --> G[Puzzle Logic Service\nPython FastAPI]
    G --> H[Reverse Simulation Generator]
    G --> I[BFS/IDA* Solver]
    G --> J[Modifier Mixer]

    F --> K[AI Orchestrator Optional Post Launch\nLLM Prompting Layer]
    K --> L[GPT API\nProfile + Difficulty Params]
    L --> K
    K --> G

    B --> M[Auth\nApple/Google]
    B --> N[Billing\nStoreKit + Play Billing IAP]
    B --> O[Remote Config\nDifficulty + Modifier Rollout]
```