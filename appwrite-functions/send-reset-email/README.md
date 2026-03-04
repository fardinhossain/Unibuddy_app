# UniBuddy Password Reset Email Function

This Appwrite Function sends password reset emails with 6-digit codes.

## Setup Instructions

### 1. Create the Function in Appwrite Console

1. Go to your Appwrite Console → Functions
2. Click "Create Function"
3. **Function Details**:
   - **Name**: `send-reset-email`
   - **Function ID**: (note this down - you'll need it)
   - **Runtime**: `Node.js 18.0`
   - **Entry Point**: `main.js`

### 2. Set Environment Variables

In the Function settings, add these environment variables:

**Option A: Using Resend (Recommended)**
- `RESEND_API_KEY`: Your Resend API key
  - Sign up at https://resend.com/
  - Free tier: 3,000 emails/month
  - Get API key from dashboard

**Option B: Using SendGrid**
- `SENDGRID_API_KEY`: Your SendGrid API key
  - Sign up at https://sendgrid.com/
  - Free tier: 100 emails/day
  - Get API key from dashboard

### 3. Upload Function Code

**Method A: Manual Upload**
1. Zip the contents of this folder (main.js, package.json)
2. Upload to your function in Appwrite Console
3. Deploy

**Method B: Git Integration**
1. Push this folder to your Git repository
2. Connect Appwrite to your Git repo
3. Set build commands and deploy

### 4. Update Flutter Code

After creating the function, copy the Function ID and update:

```dart
// In password_reset_service.dart
final String emailFunctionId = 'YOUR_ACTUAL_FUNCTION_ID'; // Replace this
```

### 5. Set Function Permissions

In Function settings → Permissions:
- **Execute Access**: `Any` (so your app can call it)

## Email Services Comparison

| Service | Free Tier | Setup Difficulty | Reliability |
|---------|-----------|------------------|-------------|
| **Resend** | 3,000/month | Easy | High |
| **SendGrid** | 100/day | Medium | High |
| **Mailgun** | 5,000/month | Medium | High |

## Testing

The function will:
1. ✅ Send beautifully formatted HTML emails
2. ✅ Handle errors gracefully
3. ✅ Log detailed information
4. ✅ Support multiple email providers

## Email Template Features

- 🎨 Modern, responsive design
- 📱 Mobile-friendly layout
- 🔐 Clear security messaging
- ⏰ Expiration warnings
- 🎯 Professional branding

## Troubleshooting

- Check Function logs in Appwrite Console
- Verify environment variables are set
- Ensure email service API keys are valid
- Check domain verification (for production)
