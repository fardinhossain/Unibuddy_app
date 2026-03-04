import { Client, Databases, Query } from 'node-appwrite';

export default async ({ req, res, log, error }) => {
  try {
    if (req.method !== 'POST') {
      return res.json({ error: 'Method not allowed' }, 405);
    }
    const body = JSON.parse(req.body || '{}');
    const {
      conversationId,
      databaseId,
      messagesCollectionId,
      conversationsCollectionId,
      requesterId,
    } = body;
    if (!conversationId || !databaseId || !messagesCollectionId || !conversationsCollectionId || !requesterId) {
      return res.json({ error: 'Missing fields' }, 400);
    }

    const endpoint = (process.env.APPWRITE_FUNCTION_ENDPOINT || process.env.APPWRITE_FUNCTION_API_ENDPOINT || process.env.APPWRITE_API_ENDPOINT || process.env.APPWRITE_ENDPOINT || '').replace(/\/?v1\/?$/, '') + '/v1';
    const project = process.env.APPWRITE_FUNCTION_PROJECT_ID || process.env.APPWRITE_PROJECT_ID;
    const apiKey = process.env.APPWRITE_API_KEY;

    const client = new Client().setEndpoint(endpoint).setProject(project).setKey(apiKey);
    const databases = new Databases(client);

    // Validate requester has read access to the conversation
    let convo;
    try {
      convo = await databases.getDocument(databaseId, conversationsCollectionId, conversationId);
    } catch (e) {
      return res.json({ error: 'Conversation not found or no access' }, 404);
    }

    const participants = Array.isArray(convo.participants) ? convo.participants : (convo.data?.participants || []);
    if (!participants.includes(requesterId)) {
      return res.json({ error: 'Requester is not a participant' }, 403);
    }

    // Delete messages in pages
    let cursor = undefined;
    while (true) {
      const queries = [
        Query.equal('conversationId', conversationId),
        Query.limit(100),
      ];
      if (cursor) queries.push(Query.cursorAfter(cursor));
      const resList = await databases.listDocuments(databaseId, messagesCollectionId, queries);
      const docs = resList.documents || [];
      if (!docs.length) break;
      for (const doc of docs) {
        try {
          await databases.deleteDocument(databaseId, messagesCollectionId, doc.$id);
        } catch (e) {
          log(`Failed to delete message ${doc.$id}: ${e.message}`);
        }
      }
      if (docs.length < 100) break;
      cursor = docs[docs.length - 1].$id;
    }

    // Delete the conversation document itself
    try {
      await databases.deleteDocument(databaseId, conversationsCollectionId, conversationId);
    } catch (e) {
      // If not deletable, try to remove requester from participants (soft-leave)
      const remaining = participants.filter((p) => p !== requesterId);
      try {
        await databases.updateDocument(databaseId, conversationsCollectionId, conversationId, { participants: remaining });
      } catch (e2) {
        // ignore final failure
      }
    }

    return res.json({ ok: true }, 200);
  } catch (e) {
    error(e);
    return res.json({ error: e.message || String(e) }, 500);
  }
};
