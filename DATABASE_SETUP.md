# Database Setup for Password Reset System

## Required Appwrite Database Collection

You need to create a new collection in your Appwrite database for storing password reset codes.

### Collection Details:
- **Collection ID**: `password_reset_codes`
- **Database ID**: `68aa187c00265475d0d5` (your existing database)

### Attributes Required:

1. **email** (String, Required)
   - Size: 255
   - Default: None
   - Array: No

2. **code** (String, Required) 
   - Size: 6
   - Default: None
   - Array: No

3. **expires_at** (String, Required)
   - Size: 50
   - Default: None
   - Array: No

4. **used** (Boolean, Required)
   - Default: false
   - Array: No

5. **created_at** (String, Required)
   - Size: 50
   - Default: None  
   - Array: No

### Indexes Required:

1. **Index for email lookup**
   - Key: `email_index`
   - Type: key
   - Attributes: `email`

2. **Index for code lookup**
   - Key: `email_code_index` 
   - Type: key
   - Attributes: `email`, `code`, `used`

### Permissions:

Set the following permissions for the collection:

**Create Documents**: 
- Any (so the app can create reset codes)

**Read Documents**:
- Any (so the app can verify codes)

**Update Documents**: 
- Any (so the app can mark codes as used)

**Delete Documents**:
- Any (so the app can clean up expired codes)

## Email Service Setup (Optional)

For production use, you can set up EmailJS:

1. Go to https://www.emailjs.com/
2. Create a free account
3. Set up an email service (Gmail, Outlook, etc.)
4. Create an email template with these variables:
   - `{{to_email}}` - recipient email
   - `{{reset_code}}` - the 6-digit code
   - `{{app_name}}` - UniBuddy
   - `{{expiry_time}}` - 15 minutes

5. Update the service in `password_reset_service.dart`:
   ```dart
   const serviceId = 'YOUR_SERVICE_ID';
   const templateId = 'YOUR_TEMPLATE_ID'; 
   const publicKey = 'YOUR_PUBLIC_KEY';
   ```

## Testing

For testing purposes, the system will print reset codes to the console if email sending fails.

Look for messages like:
```
📧 RESET CODE FOR user@example.com: 123456 (Valid for 15 minutes)
```
