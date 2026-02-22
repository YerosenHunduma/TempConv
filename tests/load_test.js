/**
 * TempConv — k6 gRPC Load Test
 *
 * Targets the Envoy proxy's gRPC port directly (port 8080 in gRPC-web mode,
 * or 50051 on the backend if testing raw gRPC without Envoy).
 *
 * Usage (against live GKE Envoy):
 *   k6 run --env ENVOY_HOST=<ENVOY_EXTERNAL_IP>:8080 tests/load_test.js
 *
 * Usage (local docker-compose):
 *   k6 run tests/load_test.js
 *
 * The script uses k6's native gRPC support to send unary RPCs.
 * Because Envoy's gRPC port also accepts plain gRPC (not only gRPC-web),
 * k6 can communicate with it directly over HTTP/2.
 */

import grpc from 'k6/net/grpc';
import { check, sleep } from 'k6';
import { Counter, Rate, Trend } from 'k6/metrics';

// ── Custom metrics ────────────────────────────────────────────────────────────
const grpcErrors    = new Counter('grpc_errors');
const successRate   = new Rate('grpc_success_rate');
const cToFDuration  = new Trend('celsius_to_fahrenheit_duration_ms', true);
const fToCDuration  = new Trend('fahrenheit_to_celsius_duration_ms', true);

// ── gRPC client ───────────────────────────────────────────────────────────────
const client = new grpc.Client();
// Load .proto so k6 knows the schema (run from project root: k6 run tests/load_test.js)
client.load(['proto'], 'tempconv.proto');

// ── Load test stages ──────────────────────────────────────────────────────────
export const options = {
  stages: [
    { duration: '30s', target: 10  },   // ramp up to 10 VUs
    { duration: '1m',  target: 50  },   // ramp up to 50 VUs (moderate load)
    { duration: '1m',  target: 100 },   // ramp up to 100 VUs (peak load)
    { duration: '30s', target: 100 },   // hold peak
    { duration: '30s', target: 0   },   // ramp down
  ],
  thresholds: {
    // 95th-percentile latency must stay under 200 ms
    'celsius_to_fahrenheit_duration_ms': ['p(95)<200'],
    'fahrenheit_to_celsius_duration_ms': ['p(95)<200'],
    // Error rate must stay below 1%
    'grpc_success_rate': ['rate>0.99'],
    // k6 built-in: overall gRPC call duration
    'grpc_req_duration': ['p(95)<250'],
  },
};

// ── Default setup: connect once per VU ───────────────────────────────────────
const ENVOY_HOST = __ENV.ENVOY_HOST || 'localhost:8080';

export default function () {
  client.connect(ENVOY_HOST, { plaintext: true });

  // ── Test 1: CelsiusToFahrenheit ──────────────────────────────────────────
  const ctofStart = Date.now();
  const ctofResp = client.invoke('tempconv.TempConverter/CelsiusToFahrenheit', {
    celsius: Math.random() * 200 - 100,   // random value between -100 and +100
  });
  cToFDuration.add(Date.now() - ctofStart);

  const ctofOk = check(ctofResp, {
    'C→F status is OK': (r) => r && r.status === grpc.StatusOK,
    'C→F has fahrenheit field': (r) => r && r.message && r.message.fahrenheit !== undefined,
  });
  if (!ctofOk) grpcErrors.add(1);
  successRate.add(ctofOk);

  // ── Test 2: FahrenheitToCelsius ──────────────────────────────────────────
  const ftocStart = Date.now();
  const ftocResp = client.invoke('tempconv.TempConverter/FahrenheitToCelsius', {
    fahrenheit: Math.random() * 360 - 180,
  });
  fToCDuration.add(Date.now() - ftocStart);

  const ftocOk = check(ftocResp, {
    'F→C status is OK': (r) => r && r.status === grpc.StatusOK,
    'F→C has celsius field': (r) => r && r.message && r.message.celsius !== undefined,
  });
  if (!ftocOk) grpcErrors.add(1);
  successRate.add(ftocOk);

  client.close();
  sleep(0.1);   // 100 ms think time — simulates real user pacing
}
