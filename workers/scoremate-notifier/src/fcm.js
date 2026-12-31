// Firebase Cloud Messaging HTTP v1.

const TOPIC_RE = /^[a-zA-Z0-9\-_.~%]{1,900}$/;

/** FCM conditions allow at most 5 topics. */
export function condition(topics) {
  const t = [...new Set(topics)].filter((x) => TOPIC_RE.test(x)).slice(0, 5);
  if (t.length === 0) throw new Error('No valid topics');
  return t.map((x) => `'${x}' in topics`).join(' || ');
}

/**
 * Builds an FCM v1 message. Notification messages are shown by Android itself
 * when the app is closed or in the background.
 */
export function buildMessage({ topics, title, body, data = {}, tag, ttlSeconds = 600, image }) {
  const message = {
    notification: { title, body, ...(image ? { image } : {}) },
    data: Object.fromEntries(Object.entries(data).map(([k, v]) => [k, String(v ?? '')])),
    android: {
      priority: 'HIGH',
      ttl: `${ttlSeconds}s`,
      notification: {
        channel_id: 'live_scores',
        icon: 'ic_stat_scoremate',
        color: '#C6FF3D',
        ...(tag ? { tag } : {}),
      },
    },
  };
  if (topics.length === 1) message.topic = topics[0];
  else message.condition = condition(topics);
  return { message };
}

export async function send(projectId, token, payload, fetchImpl = fetch) {
  const r = await fetchImpl(`https://fcm.googleapis.com/v1/projects/${projectId}/messages:send`, {
    method: 'POST',
    headers: { authorization: `Bearer ${token}`, 'content-type': 'application/json' },
    body: JSON.stringify(payload),
  });
  const text = await r.text();
  if (!r.ok) throw new Error(`FCM ${r.status}: ${text.slice(0, 300)}`);
  return JSON.parse(text).name;
}
