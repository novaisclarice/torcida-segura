// Firebase Cloud Function: recebe o SOS e envia push para todos do tópico da arena.
const { onCall, HttpsError } = require("firebase-functions/v2/https");
const admin = require("firebase-admin");
admin.initializeApp();

const INTERVALO_MS = 60 * 1000; // 1 SOS por minuto por pessoa

exports.enviarSos = onCall({ region: "southamerica-east1" }, async (req) => {
  if (!req.auth) throw new HttpsError("unauthenticated", "Login necessário.");
  const uid = req.auth.uid;
  const { arena, portao, lat, lng } = req.data || {};

  if (typeof arena !== "string" || !/^arena_[a-z0-9_]{1,40}$/.test(arena)) {
    throw new HttpsError("invalid-argument", "Arena inválida.");
  }

  // Limite de envio (evita spam e falsos alarmes em sequência)
  const db = admin.firestore();
  const limRef = db.collection("limites").doc(uid);
  await db.runTransaction(async (t) => {
    const snap = await t.get(limRef);
    const agora = Date.now();
    if (snap.exists && agora - snap.data().ultimo < INTERVALO_MS) {
      throw new HttpsError("resource-exhausted", "Aguarde para enviar de novo.");
    }
    t.set(limRef, { ultimo: agora });
  });

  // Registro para a equipe de segurança
  await db.collection("alertas").add({
    arena, portao: String(portao || ""), uid,
    lat: lat ?? null, lng: lng ?? null,
    criadoEm: admin.firestore.FieldValue.serverTimestamp(),
  });

  await admin.messaging().send({
    topic: arena,
    notification: {
      title: "Alerta SOS",
      body: `Alguém pediu ajuda perto do Portão ${portao || "?"}.`,
    },
    data: { uid, lat: String(lat ?? ""), lng: String(lng ?? "") },
    android: { priority: "high", notification: { channelId: "sos_alta" } },
    apns: {
      headers: { "apns-priority": "10" },
      payload: { aps: { sound: "default", "interruption-level": "time-sensitive" } },
    },
  });

  return { ok: true };
});