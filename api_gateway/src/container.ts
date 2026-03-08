import type { AppConfig } from "./config.js";
import { AntiCheatService } from "./services/antiCheatService.js";
import { EconomyService } from "./services/economyService.js";
import { JwtService } from "./services/jwtService.js";
import { LogicClient } from "./services/logicClient.js";
import { StrictProviderVerifier, type ProviderVerifier } from "./services/providerVerifier.js";
import { SessionStore } from "./services/sessionStore.js";
import { TelemetryService } from "./services/telemetryService.js";
import { TournamentService } from "./services/tournamentService.js";

export type ServiceContainer = {
  config: AppConfig;
  providerVerifier: ProviderVerifier;
  jwtService: JwtService;
  sessionStore: SessionStore;
  logicClient: LogicClient;
  telemetryService: TelemetryService;
  tournamentService: TournamentService;
  economyService: EconomyService;
  antiCheatService: AntiCheatService;
};

export function createContainer(config: AppConfig): ServiceContainer {
  return {
    config,
    providerVerifier: new StrictProviderVerifier(),
    jwtService: new JwtService(config),
    sessionStore: new SessionStore(),
    logicClient: new LogicClient(config),
    telemetryService: new TelemetryService(),
    tournamentService: new TournamentService(),
    economyService: new EconomyService(),
    antiCheatService: new AntiCheatService()
  };
}
