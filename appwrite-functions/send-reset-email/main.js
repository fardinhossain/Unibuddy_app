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

    // Log the API key (first 8 characters only for security)
    log(`Using API key: ${RESEND_API_KEY.substring(0, 8)}...`);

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
                <h2 style="color: #1a1a2e; margin: 0 0 20px 0; font-size: 24px;">Reset Your Password</h2>
                
                <p style="color: #374151; margin: 0 0 20px 0; line-height: 1.6;">
                  Hello! We received a request to reset your UniBuddy account password. 
                  Use the code below to complete your password reset:
                </p>
                
                <div style="background: #f3f4f6; border-radius: 12px; padding: 24px; text-align: center; margin: 24px 0;">
                  <p style="color: #6b7280; margin: 0 0 8px 0; font-size: 14px; font-weight: 500;">Your Reset Code</p>
                  <div style="background: white; border-radius: 8px; padding: 16px; display: inline-block; border: 2px solid #e5e7eb;">
                    <span style="color: #1a1a2e; font-size: 32px; font-weight: bold; letter-spacing: 8px; font-family: monospace;">${code}</span>
                  </div>
                </div>
                
                <div style="background: #fef3cd; border: 1px solid #f59e0b; border-radius: 8px; padding: 16px; margin: 20px 0;">
                  <p style="color: #92400e; margin: 0; font-size: 14px;">
                    ⏰ <strong>This code will expire in 15 minutes</strong>
                  </p>
                </div>
                
                <p style="color: #374151; margin: 20px 0 0 0; line-height: 1.6;">
                  If you didn't request this password reset, please ignore this email. 
                  Your account will remain secure.
                </p>
              </div>
              
              <div style="text-align: center; margin-top: 30px; padding-top: 20px; border-top: 1px solid #e5e7eb;">
                <p style="color: #9ca3af; margin: 0; font-size: 12px;">
                  This email was sent by UniBuddy • University Student Platform
                </p>
              </div>
            </div>
          `,
        }),
      });

      const emailResult = await emailResponse.json();
      
      if (emailResponse.ok) {
        log(`Email sent successfully via Resend. ID: ${emailResult.id}`);
        return res.json({
          success: true,
          message: 'Email sent successfully',
          provider: 'resend',
          emailId: emailResult.id
        });
      } else {
        error(`Resend API error: ${JSON.stringify(emailResult)}`);
        return res.json({
          success: false,
          message: `Email sending failed: ${emailResult.message || 'Unknown error'}`
        }, 400);
      }
      
    } catch (emailError) {
      error(`Email sending error: ${emailError.message}`);
      return res.json({
        success: false,
        message: `Email service error: ${emailError.message}`
      }, 500);
    }
    
  } catch (e) {
    error(`Function error: ${e.message}`);
    return res.json({
      success: false,
      message: `Function error: ${e.message}`
    }, 500);
  }
};
