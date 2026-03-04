# How to Use the Password Reset System

## 🧪 **Current Testing Mode**

Since email service isn't set up yet, the system works in **console mode**:

### **How to Test:**

1. **Enter Email**: Use `gamingnidraf@gmail.com` in the reset dialog
2. **Check Console**: Look for this message in your VS Code terminal:
   ```
   📧 RESET CODE FOR gamingnidraf@gmail.com: 123456 (Valid for 15 minutes)
   💡 Check your console for the code above!
   ```
3. **Use the Code**: Copy the 6-digit number (like `123456`) from console
4. **Enter Code**: Paste it in Step 2 of the dialog
5. **Set Password**: Create your new password in Step 3

## 📧 **To Enable Real Email Sending**

### **Option A: EmailJS (Free & Easy)**

1. **Sign Up**: Go to https://emailjs.com/ 
2. **Create Service**: Add Gmail/Outlook email service
3. **Create Template**: 
   ```
   Subject: UniBuddy Password Reset
   
   Hello,
   
   Your password reset code is: {{reset_code}}
   
   This code expires in {{expiry_time}}.
   
   - {{app_name}} Team
   ```
4. **Get Credentials**: Copy Service ID, Template ID, and Public Key
5. **Update Code**: Uncomment the email section in `password_reset_service.dart`

### **Option B: Use Appwrite Functions (Recommended)**

Appwrite Functions allow you to create server-side logic that can send emails securely.

#### **Step 1: Create the Function**

1. **Go to Appwrite Console** → Functions → Create Function
2. **Function Details**:
   - Name: `send-reset-email`
   - Runtime: `Node.js 18.0`
   - Execute Access: `Any` (so your app can call it)

#### **Step 2: Function Code**

Create `main.js` in your function:

```javascript
import { Client, Databases } from 'node-appwrite';

export default async ({ req, res, log, error }) => {
  try {
    const { email, code } = JSON.parse(req.body);
    
    if (!email || !code) {
      throw new Error('Email and code are required');
    }

    // Using a simple email service (you can choose one):
    
    // Option A: Using Resend (recommended)
    const resendResponse = await fetch('https://api.resend.com/emails', {
      method: 'POST',
      headers: {
        'Authorization': 'Bearer YOUR_RESEND_API_KEY',
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({
        from: 'UniBuddy <noreply@yourdomain.com>',
        to: [email],
        subject: 'UniBuddy Password Reset Code',
        html: `
          <div style="font-family: Arial, sans-serif; max-width: 600px; margin: 0 auto;">
            <h2 style="color: #1a1a2e;">Password Reset Code</h2>
            <p>Hello,</p>
            <p>Your password reset code for UniBuddy is:</p>
            <div style="background: #f5f5f5; padding: 20px; text-align: center; margin: 20px 0;">
              <h1 style="color: #1a1a2e; font-size: 32px; margin: 0; letter-spacing: 8px;">${code}</h1>
            </div>
            <p>This code will expire in 15 minutes.</p>
            <p>If you didn't request this reset, please ignore this email.</p>
            <hr style="margin: 30px 0; border: none; border-top: 1px solid #eee;">
            <p style="color: #666; font-size: 12px;">- UniBuddy Team</p>
          </div>
        `,
      }),
    });

    if (!resendResponse.ok) {
      throw new Error('Failed to send email');
    }

    log('Email sent successfully to: ' + email);
    
    return res.json({
      success: true,
      message: 'Email sent successfully'
    });

  } catch (err) {
    error('Email sending failed: ' + err.message);
    return res.json({
      success: false,
      error: err.message
    }, 500);
  }
};
```

#### **Step 3: Environment Variables**

In your Appwrite Function settings, add:
- `RESEND_API_KEY`: Your Resend API key (get free at resend.com)

#### **Step 4: Deploy Function**

1. Upload your code or connect to Git
2. Deploy the function
3. Note the Function ID (you'll need this)

#### **Step 5: Update Your Flutter Code**

```dart
// Add to password_reset_service.dart
import 'package:appwrite/appwrite.dart';

class PasswordResetService {
  late final Functions functions;
  
  PasswordResetService(this.client) {
    account = Account(client);
    databases = Databases(client);
    functions = Functions(client); // Add this line
  }

  Future<void> _sendResetEmail(String email, String code) async {
    try {
      final execution = await functions.createExecution(
        functionId: 'YOUR_FUNCTION_ID', // Replace with your function ID
        body: json.encode({
          'email': email,
          'code': code,
        }),
      );

      if (execution.responseStatusCode == 200) {
        print('✅ Email sent successfully via Appwrite Functions');
      } else {
        throw Exception('Function execution failed');
      }
    } catch (e) {
      print('⚠️ Appwrite Function email failed: $e');
      // Fallback to console
      print('📧 RESET CODE FOR $email: $code (Valid for 15 minutes)');
    }
  }
}
```

#### **Alternative Email Services for Functions:**

**Resend (Recommended)**:
- Simple setup
- Free tier: 3,000 emails/month
- Great developer experience

**SendGrid**:
- Free tier: 100 emails/day
- Enterprise-grade

**Mailgun**:
- Free tier: 5,000 emails/month
- Reliable delivery

### **Option C: Third-party Services**

- SendGrid
- Mailgun  
- AWS SES
- Resend

## ✅ **Current Status**

- ✅ Beautiful UI working perfectly
- ✅ 6-digit code generation
- ✅ Console output for testing
- ✅ Code verification system
- ⏳ Email service (optional upgrade)

**The system is fully functional for testing!** Just check the console for your reset codes.

---

## 🔐 Apply the New Password on the Server (Required)

To make the new password take effect (so the old one stops working), deploy a small server function that updates the user’s password via the Admin API after code verification.

### 1) Create the function in Appwrite

- Name: `apply-reset-password`
- Runtime: `Node.js 18`
- Entry point: `main.js`
- Execute Access: `Any`
- Source: `appwrite-functions/apply-reset-password/` (contains `main.js` and `package.json`)

### 2) Environment Variables

- `APPWRITE_API_KEY` (required)
  - Create it in Appwrite Console → Project Settings → API Keys → Create API Key
  - Select scopes:
    - users.read
    - users.write
    - databases.read
    - databases.write
    - documents.read
    - documents.write
  - Copy the generated key and paste it into the function’s env var. Keep it secret.
- `APPWRITE_ENDPOINT` (optional; defaults to `https://cloud.appwrite.io/v1`)

Notes:
- The API key goes ONLY into the server function env vars. Do not put it in Flutter.
- `APPWRITE_FUNCTION_PROJECT_ID` is automatically available inside the function.

### 3) Do I need a new collection ID?

You need a collection that stores reset codes. If you already created one with ID `password_reset_codes`, you’re good.

- Expected attributes:
  - `email` (String)
  - `code` (String)
  - `expires_at` (String or Datetime)
  - `used` (Boolean)

If your existing collection has a different ID, update these constants in code to match your real IDs:

- In Flutter: `lib/services/password_reset_service.dart`
- In Function: `appwrite-functions/apply-reset-password/main.js`

### 4) Deploy and wire it up

1. Deploy `apply-reset-password` function code (zip `main.js` + `package.json` or connect Git)
2. Copy the Function ID
3. In Flutter, open `lib/services/password_reset_service.dart` and set:
   - `applyResetFunctionId = '<YOUR_FUNCTION_ID>'`
4. Run the flow: request code → verify code → set new password → login should only accept the new password
