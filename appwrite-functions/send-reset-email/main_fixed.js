export default async ({ req, res, log, error }) => {
  try {
    // Parse the request body
    const { email, code, name } = JSON.parse(req.body || '{}');
    
    if (!email || !code) {
      error('Email and code are required');
      return res.json({
        success: false,
        message: 'Email and code are required'
      }, 400);
    }

    log(`Sending reset code to: ${email}`);
    log(`Payload parsed: email=${email}, code=${code}, name=${name}`);

    // Get Resend API key from environment
    const RESEND_API_KEY = process.env.RESEND_API_KEY;
    
    if (!RESEND_API_KEY) {
      error('RESEND_API_KEY environment variable not set');
      return res.json({
        success: false,
        message: 'Email service not configured'
      }, 500);
    }

    // Log the API key (first 10 characters for verification)
    log(`Using API key: ${RESEND_API_KEY.substring(0, 10)}...`);

    // Send email using Resend API
    try {
      const fromAddress = 'noreply@novosoftai.dev';
      log(`Preparing to send email. From: ${fromAddress}, To: ${email}`);

      const emailResponse = await fetch('https://api.resend.com/emails', {
        method: 'POST',
        headers: {
          'Authorization': `Bearer ${RESEND_API_KEY}`,
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({
          from: fromAddress,
          to: [email],
          subject: 'UniBuddy Password Reset Code',
          html: `
            <div style="font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, sans-serif; max-width: 600px; margin: 0 auto; padding: 20px;">
              <div style="text-align: center; margin-bottom: 30px;">
                <h1 style="color: #1a1a2e; margin: 0;">UniBuddy</h1>
                <p style="color: #666; margin: 5px 0 0 0;">Password Reset</p>
              </div>
              
              <div style="background: white; border-radius: 16px; padding: 30px; box-shadow: 0 4px 6px rgba(0, 0, 0, 0.1); border: 1px solid #e5e7eb;">
                <h2 style="color: #1a1a2e; margin-top: 0; margin-bottom: 20px;">Password Reset Request</h2>
                
                <p style="color: #4b5563; margin-bottom: 25px; line-height: 1.6;">
                  Hello ${name || 'there'},
                </p>
                
                <p style="color: #4b5563; margin-bottom: 25px; line-height: 1.6;">
                  We received a request to reset your password. Use the verification code below to proceed with resetting your password:
                </p>
                
                <div style="text-align: center; margin: 30px 0;">
                  <div style="background: #f3f4f6; border: 2px dashed #d1d5db; border-radius: 12px; padding: 25px; display: inline-block;">
                    <div style="font-size: 32px; font-weight: bold; color: #1a1a2e; letter-spacing: 8px; font-family: 'Courier New', monospace;">
                      ${code}
                    </div>
                  </div>
                </div>
                
                <p style="color: #6b7280; font-size: 14px; margin-bottom: 25px; line-height: 1.6;">
                  This code will expire in 10 minutes for security reasons.
                </p>
                
                <p style="color: #6b7280; font-size: 14px; margin-bottom: 0; line-height: 1.6;">
                  If you didn't request this password reset, please ignore this email or contact support if you have concerns.
                </p>
              </div>
              
              <div style="text-align: center; margin-top: 30px;">
                <p style="color: #9ca3af; font-size: 12px; margin: 0;">
                  © 2024 UniBuddy. All rights reserved.
                </p>
              </div>
            </div>
          `,
        }),
      });

      if (!emailResponse.ok) {
        const errorData = await emailResponse.text();
        error(`Resend API error: ${errorData}`);
        return res.json({
          success: false,
          message: `Failed to send email: ${errorData}`,
        }, 500);
      }

      const result = await emailResponse.json();
      log('Email sent successfully.');
      log(`Email ID: ${result.id}`);

      return res.json({
        success: true,
        message: 'Password reset email sent successfully',
        emailId: result.id
      });

    } catch (fetchError) {
      error(`Network error: ${fetchError.message}`);
      return res.json({
        success: false,
        message: `Network error: ${fetchError.message}`,
      }, 500);
    }

  } catch (parseError) {
    error(`Error parsing request: ${parseError.message}`);
    return res.json({
      success: false,
      message: 'Invalid request format'
    }, 400);
  }
};
