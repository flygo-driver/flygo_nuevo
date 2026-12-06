/**
 * Credenciales Pronesoft (Firebase Secret Manager).
 *
 *   firebase functions:secrets:set PRONESOFT_CLIENT_ID
 *   firebase functions:secrets:set PRONESOFT_CLIENT_SECRET
 *
 * Emulador: functions/.secret.local (no commitear).
 */
import { defineSecret } from "firebase-functions/params";

export const pronesoftClientIdSecret = defineSecret("PRONESOFT_CLIENT_ID");
export const pronesoftClientSecretSecret = defineSecret("PRONESOFT_CLIENT_SECRET");
export const pronesoftApiBaseSecret = defineSecret("PRONESOFT_API_BASE");

/** Pasar a `secrets:` en el trigger que emite e-CF al completar viaje. */
export const pronesoftRuntimeSecrets = [
  pronesoftClientIdSecret,
  pronesoftClientSecretSecret,
  pronesoftApiBaseSecret,
];