# UniBuddy Apply Reset Password Function

Server-side function to securely apply a password reset after the user verifies a 6-digit code.

## What it does
- Validates the reset code document in the `password_reset_codes` collection
- Ensures the code is used (verified) and not expired
- Finds the Appwrite user by email (Admin)
- Updates the user's password via Admin API
- Cleans up reset documents for that email

## Deploy
1. Create a new Function in Appwrite Console
   - Name: `apply-reset-password`
   - Runtime: `Node.js 18`
   - Entry Point: `main.js`
   - Execute Access: `Any`
2. Environment Variables
   - `APPWRITE_API_KEY` (required): An API key with `users.read`, `users.write`, `databases.read`, `databases.write`
   - `APPWRITE_ENDPOINT` (optional): Defaults to `https://cloud.appwrite.io/v1`
3. Deploy and note the Function ID

## Call from Flutter
Update `password_reset_service.dart` to call this function with:
```json
{
  "email": "user@example.com",
  "code": "123456",
  "newPassword": "StrongPass!23"
}
```

Response (200):
```json
{ "success": true, "message": "Password updated successfully" }
```
