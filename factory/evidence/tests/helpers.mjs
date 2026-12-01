import { expect, APP_URL, MOCK_URL } from '../scripts/sandbox.mjs';

// Seed admin (factory/seed.sql); all dummies.
export const ADMIN = { email: 'admin@factory.local', password: 'local-dev-only' };
const API_KEY = 'localdevonlyadminapikey00000000000000000';
export const MAILPIT_URL = 'http://mailpit:8025';

// The browser login form (the proof logs in before its video starts).
export async function login(page) {
  await page.goto('/login');
  await page.getByLabel('Email').fill(ADMIN.email);
  await page.getByLabel('Password').fill(ADMIN.password);
  await page.getByRole('button', { name: 'Log In' }).click();
  await expect(page).not.toHaveURL(/\/login/);
}

// Redash API with the seed admin's API key (no session, no CSRF token needed).
export async function api(request, method, path, data) {
  const res = await request.fetch(`${APP_URL}${path}`, {
    method,
    headers: { Authorization: `Key ${API_KEY}` },
    data,
  });
  expect(res.ok(), `${method} ${path}: ${res.status()}`).toBeTruthy();
  return res.json();
}

// Every message the Slack mock received (payload as Redash sent it).
export async function slackMessages(request) {
  return (await request.get(`${MOCK_URL}/_mock/events`)).json();
}

// Waits for the worker's alert check to post to Slack and returns the first message's attachment.
export async function firstSlackAttachment(request) {
  let messages = [];
  await expect
    .poll(async () => (messages = await slackMessages(request)).length, { message: 'Slack message from the alert check', timeout: 30_000 })
    .toBeGreaterThan(0);
  return messages[0].payload.attachments[0];
}

export const description = (attachment) => attachment.fields.find((f) => f.title === 'Description')?.value;

// Redash's own HTML table rendering of query 1's row, as stored in the warehouse (factory/db-init).
export const ROW = {
  user: "o'brien",
  info: "UPDATE orders SET status = 'held' WHERE team = 'R&D' AND total < 100",
};
