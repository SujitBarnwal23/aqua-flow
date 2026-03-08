import http from 'k6/http';
import { check, sleep } from 'k6';

export const options = {
  vus: 10,
  duration: '30s',
  thresholds: {
    http_req_duration: ['p(95)<300'],
    checks: ['rate>0.99'],
  },
};

export default function () {
  const base = __ENV.BASE_URL || 'http://localhost:3000';
  const health = http.get(`${base}/healthz`);
  check(health, {
    'health status is 200': (r) => r.status === 200,
  });

  sleep(0.5);
}
