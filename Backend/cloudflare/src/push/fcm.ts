// Android's push, through FCM HTTP v1 (CLOUDFLARE_PLAN.md §2.5): stubbed until Android starts. Then
// the Worker signs a short Google service-account token (RS256, with WebCrypto, from the secret
// GOOGLE_SERVICE_KEY) and posts to
// https://fcm.googleapis.com/v1/projects/<FIREBASE_PROJECT>/messages:send. Until then a
// notification to an FCM device is only kept, like one with no APNs key (`GET /v1/dev/pushes`).

export type FcmResult = "stubbed";

export function sendFcm(): FcmResult {
  return "stubbed";
}
