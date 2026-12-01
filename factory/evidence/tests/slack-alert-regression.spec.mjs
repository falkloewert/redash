import { test, expect, MOCK_URL } from '../scripts/sandbox.mjs';
import { api, description, firstSlackAttachment, login, MAILPIT_URL, ROW } from './helpers.mjs';

// getredash/redash#7362: the worker's alert check renders the custom template for Slack.

test('Slack message keeps quotes and escapes only &, < and > (Slack format)', async ({ page, request }) => {
  await login(page);
  await page.goto('/queries/1');
  await page.getByRole('button', { name: 'Refresh', exact: true }).click();
  await expect(page.getByRole('cell', { name: ROW.user, exact: true })).toBeVisible({ timeout: 30_000 });

  const attachment = await firstSlackAttachment(request);
  expect(attachment.text).toBe('Queries blocked over 10 s: 42 s');
  const body = description(attachment);
  expect(body).toContain(`'user_name': "o'brien"`);
  expect(body).toContain("WHERE team = 'R&amp;D' AND total &lt; 100");
  expect(body).not.toContain('&#x27;');
  expect(body).not.toContain('&quot;');

  // The mock page shows it as Slack would: & and < decoded, quotes as typed.
  await page.goto(MOCK_URL);
  await expect(page.getByText(ROW.info, { exact: false })).toBeVisible();
  await expect(page.getByText('&#x27;', { exact: false })).toHaveCount(0);
});

test('e-mail notifications still HTML-escape the same values', async ({ request }) => {
  // Subscribe the admin's own e-mail to alert 1 (no destination id = the user's address).
  await api(request, 'POST', '/api/alerts/1/subscriptions', {});
  const { job } = await api(request, 'POST', '/api/queries/1/results', { max_age: 0 });
  await expect.poll(async () => (await api(request, 'GET', `/api/jobs/${job.id}`)).job.status, { timeout: 30_000 }).toBe(3);

  let id;
  await expect
    .poll(async () => {
      const { messages } = await (await request.get(`${MAILPIT_URL}/api/v1/messages`)).json();
      id = messages[0]?.ID;
      return Boolean(id);
    }, { message: 'alert mail in Mailpit', timeout: 30_000 })
    .toBe(true);
  const mail = await (await request.get(`${MAILPIT_URL}/api/v1/message/${id}`)).json();
  expect(mail.Subject).toBe('Queries blocked over 10 s: 42 s');
  expect(mail.HTML).toContain('o&#x27;brien');
  expect(mail.HTML).toContain('R&amp;D');
  expect(mail.HTML).not.toContain("o'brien");
});
