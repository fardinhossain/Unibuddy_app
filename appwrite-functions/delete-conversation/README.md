# delete-conversation

Admin function to delete a conversation and its messages.

Environment variables required:
- APPWRITE_API_KEY: Admin API key with scope: databases.read, databases.write
- APPWRITE_FUNCTION_ENDPOINT or APPWRITE_API_ENDPOINT: Endpoint
- APPWRITE_FUNCTION_PROJECT_ID or APPWRITE_PROJECT_ID: Project ID

Input JSON body:
{
  "conversationId": "...",
  "databaseId": "...",
  "messagesCollectionId": "...",
  "conversationsCollectionId": "...",
  "requesterId": "..."
}

It validates requester has read access to the conversation and then deletes messages in batches, followed by the conversation document.
