// Appwrite Function: apply-reset-password
// Purpose: Verifies a previously validated reset code and updates the user's password via Admin API.
// Inputs (JSON body): { email: string, code: string, newPassword: string }

import { Client, Databases, Users, Query } from 'node-appwrite';

export default async ({ req, res, log, error }) => {
  try {
    if (!req.body) {
      return res.json({ success: false, message: 'Missing request body' }, 400);
    }

    const { email, code, newPassword } = JSON.parse(req.body || '{}');

    if (!email || !code || !newPassword) {
      return res.json({ success: false, message: 'email, code and newPassword are required' }, 400);
    }

    // Prefer the function-provided API endpoint to ensure region matches the project
    // Try several known env var names and normalize to include /v1
    const rawEndpoint =
      process.env.APPWRITE_FUNCTION_ENDPOINT ||
      process.env.APPWRITE_FUNCTION_API_ENDPOINT ||
      process.env.APPWRITE_API_ENDPOINT ||
      process.env.APPWRITE_ENDPOINT ||
      'https://cloud.appwrite.io/v1';

    // Ensure endpoint ends with /v1
    const endpoint = /\/v1\/?$/.test(rawEndpoint) ? rawEndpoint.replace(/\/$/, '') : `${rawEndpoint.replace(/\/$/, '')}/v1`;

    const projectId = process.env.APPWRITE_FUNCTION_PROJECT_ID || process.env.APPWRITE_PROJECT_ID;
    const apiKey = process.env.APPWRITE_API_KEY; // Create a scoped API Key with Users and Databases access

    if (!projectId || !apiKey) {
      return res.json({ success: false, message: 'Missing APPWRITE_PROJECT_ID/APPWRITE_API_KEY env vars' }, 500);
    }

  // Debug: log resolved endpoint and project (no secrets)
  try { log(`apply-reset-password using endpoint=${endpoint} project=${projectId}`); } catch {}

  const client = new Client()
      .setEndpoint(endpoint)
      .setProject(projectId)
      .setKey(apiKey);

    const databases = new Databases(client);
    const users = new Users(client);

    // CONFIG: Update to match your database and collection IDs
    const databaseId = '68aa187c00265475d0d5';
    const resetCodesCollectionId = 'password_reset_codes';

    const normalizedEmail = String(email).trim().toLowerCase();

    // 1) Locate the reset code document that matches and is still valid
  const resetDocs = await databases.listDocuments(
      databaseId,
      resetCodesCollectionId,
      [
    Query.equal('email', normalizedEmail),
    Query.equal('code', String(code)),
      ]
    );

    if (!resetDocs.total || resetDocs.documents.length === 0) {
      return res.json({ success: false, message: 'Invalid reset code' }, 400);
    }

  const resetDoc = resetDocs.documents[0];
  const expiresAtRaw = (resetDoc && (resetDoc.expires_at ?? resetDoc.data?.expires_at));
  const expiresAt = new Date(expiresAtRaw);
  const used = (resetDoc && (resetDoc.used ?? resetDoc.data?.used));

    if (Number.isNaN(expiresAt.getTime()) || new Date() > expiresAt) {
      // Expired – try to delete to keep things clean
      try { await databases.deleteDocument(databaseId, resetCodesCollectionId, resetDoc.$id); } catch {}
      return res.json({ success: false, message: 'Reset code expired' }, 400);
    }

    // We expect the code to have been verified client-side already (used === true)
    if (used !== true) {
      return res.json({ success: false, message: 'Reset code not verified yet' }, 400);
    }

    // 2) Find the user by email (Admin)
    let matchingUser = null;
    try {
      const byEqual = await users.list([Query.equal('email', normalizedEmail)]);
      matchingUser = byEqual.users?.find(u => String(u.email).toLowerCase() === normalizedEmail) || null;
    } catch (e) {
      // Fallback: generic list and filter
      const byList = await users.list();
      matchingUser = byList.users?.find(u => String(u.email).toLowerCase() === normalizedEmail) || null;
    }

    if (!matchingUser) {
      return res.json({ success: false, message: 'User not found for email' }, 404);
    }

    // 3) Update the user's password (Admin)
    // Try multiple SDK variants for compatibility across Node SDK versions
    const userId = matchingUser.$id;
    const password = String(newPassword);
    let updated = false;
    let lastErr = null;

    try {
      if (typeof users.updatePassword === 'function') {
        await users.updatePassword(userId, password);
        updated = true;
      }
    } catch (e) { lastErr = e; }

    if (!updated) {
      try {
        // v14 style (object)
        await users.update(userId, { password });
        updated = true;
      } catch (e) { lastErr = e; }
    }

    if (!updated) {
      try {
        // v13 style (positional args): update(userId, email, password, phone, name, ...)
        const current = await users.get(userId);
        await users.update(
          userId,
          current.email ?? undefined,
          password,
          current.phone ?? undefined,
          current.name ?? undefined
        );
        updated = true;
      } catch (e) { lastErr = e; }
    }

    if (!updated) {
      return res.json({ success: false, message: `Password update failed: ${lastErr?.message || lastErr || 'unknown error'}` }, 500);
    }

    // 4) Cleanup: delete all reset docs for this email
    try {
      const allForEmail = await databases.listDocuments(
        databaseId,
        resetCodesCollectionId,
        [Query.equal('email', normalizedEmail)]
      );
      for (const doc of allForEmail.documents) {
        try { await databases.deleteDocument(databaseId, resetCodesCollectionId, doc.$id); } catch {}
      }
    } catch (cleanupErr) {
      log(`Cleanup warning: ${cleanupErr}`);
    }

    return res.json({ success: true, message: 'Password updated successfully' });
  } catch (err) {
    error(err?.message || String(err));
    return res.json({ success: false, message: err?.message || 'Internal error' }, 500);
  }
};
