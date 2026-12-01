import path from 'node:path';
import fs from 'node:fs/promises';
import { test, expect, MOCK_URL } from '../scripts/sandbox.mjs';
import { createProofSession, highlightLocator, highlightAndClick } from '../scripts/proof-helpers.mjs';
import { description, firstSlackAttachment, login, ROW } from './helpers.mjs';

// Proof for getredash/redash#7362: an alert with a custom template posts to Slack. Values from the query
// result must arrive as typed (o'brien, 'held'), not as HTML entities (o&#x27;brien), which Slack shows
// literally. Running the query in the browser goes through Redis and an RQ worker; the worker's alert check
// sends the message to the Slack mock, whose page shows it as a Slack channel would.

const OUT_DIR = process.env.EVIDENCE_OUT || path.resolve('./artifacts');
const SCREENSHOT_DIR = path.join(OUT_DIR, 'screenshots');

test.beforeAll(async () => {
  await fs.mkdir(SCREENSHOT_DIR, { recursive: true });
});

test('Level 1 focused proof (#7362): Slack alert text keeps quotes from the query result', async ({ page, request }) => {
  const TOTAL_STEPS = 3;
  const session = createProofSession(page, { outDir: OUT_DIR, screenshotDir: SCREENSHOT_DIR });

  // The login is not part of the ticket: done before the video starts, so the proof stays short.
  await login(page);
  await page.goto('/queries/1');
  await expect(page.getByRole('button', { name: 'Refresh', exact: true })).toBeVisible();
  session.markReady();

  // Step 1/3: run the query (worker)
  await session.beginStep(1, TOTAL_STEPS, 'Run "Blocked queries" (RQ worker, warehouse database)');
  await highlightAndClick(page, page.getByRole('button', { name: 'Refresh', exact: true }));
  const userCell = page.getByRole('cell', { name: ROW.user, exact: true });
  await expect(userCell).toBeVisible({ timeout: 30_000 });
  await expect(page.getByRole('cell', { name: ROW.info, exact: true })).toBeVisible();
  await highlightLocator(page, page.getByRole('row').filter({ has: userCell }));
  await session.finishStep({
    screenshotFile: '01-query-result.png',
    assertion: `Query 1 ran through the worker and shows user_name "${ROW.user}" and query_info "${ROW.info}"`,
  });

  // Step 2/3: the alert check triggered alert 1
  const attachment = await firstSlackAttachment(request);
  const body = description(attachment);
  expect(body).toContain(`'user_name': "o'brien"`);
  expect(body).toContain("WHERE team = 'R&amp;D' AND total &lt; 100");
  expect(body).not.toContain('&#x27;');
  await page.goto('/alerts/1');
  const status = page.getByText('STATUS: TRIGGERED');
  await expect(status).toBeVisible();
  await session.beginStep(2, TOTAL_STEPS, 'Alert "Queries blocked over 10 s" triggered (42 > 10)');
  await highlightLocator(page, status);
  await highlightLocator(page, page.getByText('Slack #alerts'));
  await session.finishStep({
    screenshotFile: '02-alert-triggered.png',
    assertion: 'Alert 1 shows STATUS: TRIGGERED with destination "Slack #alerts"; the worker posted one message to the Slack webhook',
  });

  // Step 3/3: the message in the Slack channel (mock page renders like Slack)
  await page.goto(MOCK_URL);
  const message = page.locator('.value').filter({ hasText: 'Blocked queries:' });
  await expect(message).toContainText(`"o'brien"`);
  await expect(message).toContainText(ROW.info);
  await expect(page.getByText('&#x27;', { exact: false })).toHaveCount(0);
  await session.beginStep(3, TOTAL_STEPS, 'Slack shows o\'brien and \'held\' as typed, no &#x27;');
  await highlightLocator(page, page.locator('.text').first());
  await highlightLocator(page, message);
  await session.finishStep({
    screenshotFile: '03-slack-message.png',
    assertion: `Slack message body shows "o'brien" and "${ROW.info}" (webhook payload: quotes plain, only & and < escaped as &amp; &lt;; before the fix: &#x27; and &quot;)`,
    holdEndMs: 2200,
  });

  await session.saveMetadata();
});
