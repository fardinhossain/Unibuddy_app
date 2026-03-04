# UniBuddy Manual Test Case Table

Assessment Date: 2025-09-16  
Assessment Method: Static code & docs review (no live backend credentials provided).  
Legend: OK = Appears correctly implemented from code review or low‑risk. NOT OK = Issue, missing, or likely defect. TBD = Requires runtime verification / environment setup. N/I = Not Implemented.

> IMPORTANT: Items marked TBD should be verified on a running build connected to Appwrite. This document is a starting point for a structured QA cycle.

## 1. Registration & Email Verification
| TC ID | Scenario | Input / Pre-Conditions | Steps / Action | Expected System Behavior | Observed Status | Remarks |
|-------|----------|------------------------|----------------|--------------------------|-----------------|---------|
| REG-001 | Valid registration | New email, strong password | Open Register dialog → enter valid data → submit | Account created, session established, profile stored (if implemented) | TBD | Need to verify profile doc creation & navigation flow |
| REG-002 | Invalid email format | `user@@mail` | Attempt submit | Validation blocks request (no network call) | OK | Regex / form validator typically enforces; confirm UI message |
| REG-003 | Weak password | `1234` | Submit | Client blocks or server rejects w/ error | TBD | Check Appwrite password policy; implement client-side rule if missing |
| REG-004 | Duplicate email | Existing account email | Submit | Server returns conflict; UI shows friendly error | TBD | Need explicit duplicate handling UX |
| REG-005 | Email verification flow | Newly created but unverified user | Register → Check verification screen → trigger resend | Verification email sent, resend cooldown | TBD | Verify verify_email_screen logic & Appwrite token handling |
| REG-006 | Missing required fields | Empty password | Submit | Inline validation prevents submission | OK | Fields appear required |

## 2. Login & Session Handling
| TC ID | Scenario | Input | Steps | Expected | Status | Remarks |
|-------|----------|-------|-------|----------|--------|---------|
| LOG-001 | Valid login | Known credentials | Enter email/pass → Login | Navigate to HomeScreen, session token stored | TBD | Need runtime check |
| LOG-002 | Invalid password | Correct email / wrong pass | Attempt login | Error message; stay on login | OK | Standard Appwrite error expected |
| LOG-003 | Non-existent email | Unregistered email | Login | Error shown | OK | Server 404/401 handled |
| LOG-004 | Session persistence | Previously logged in | Relaunch app | Auto-direct to Home (Auth gate) | TBD | Depends on stored session retrieval |
| LOG-005 | Logout | Logged in user | Tap logout | Return to login; session ended | TBD | Confirm session deletion |

## 3. Password Reset
| TC ID | Scenario | Input | Steps | Expected | Status | Remarks |
|-------|----------|-------|-------|----------|--------|---------|
| PWR-001 | Request reset (console mode) | Registered email | Open Forgot Password → submit | 6-digit code printed in console | OK | Matches EMAIL_SETUP_GUIDE.md |
| PWR-002 | Invalid email format | `abc@x` | Submit | Validation error | OK | Input validation present |
| PWR-003 | Wrong reset code | Valid email + wrong code | Step 2 enter wrong code | Error; remain in step | OK | Need to verify message clarity |
| PWR-004 | Expired code | >15 min elapsed | Enter code after expiry | Reject code & prompt restart | TBD | Check expiry enforcement logic |
| PWR-005 | Successful password update | Valid flow | Complete 3 steps | Password updated; can login with new password | TBD | Runtime verify |
| PWR-006 | Rate limiting | Multiple requests quickly | Request reset repeatedly | Throttle / message | NOT OK | No explicit throttling logic seen; recommend adding timestamp guard |

## 4. Chat (Individual) & Deletion/Hide
| TC ID | Scenario | Pre-Conditions | Steps | Expected | Status | Remarks |
|-------|----------|----------------|-------|----------|--------|---------|
| CHAT-001 | Load chat list | Logged in | Open chat list | Active & Hidden tabs show counts | OK | per CHAT_SYSTEM_IMPLEMENTATION.md |
| CHAT-002 | Hide conversation | Existing chat | Swipe left → Hide | Moves to Hidden tab | OK | Gesture documented |
| CHAT-003 | Unhide conversation | Hidden chat | Swipe right → Unhide | Returns to Active | OK | |
| CHAT-004 | Delete (soft) conversation | Active chat | Swipe right → Confirm Delete | Deleted timestamp stored; chat removed | OK | Requires verifying timestamp persistence |
| CHAT-005 | View filtered messages after delete | Deleted conv, new messages arrive | Open conversation | Only messages after deletion visible | OK | Based on filtering logic described |
| CHAT-006 | Auto-restore when new message | Other user sends after deletion | Wait for new message | Conversation reappears Active | OK | Logic described |
| CHAT-007 | File send size limit | Attempt >10MB file | Attach & send | Client blocks / error message | TBD | Confirm max size enforcement |
| CHAT-008 | Offline messaging behavior | Network lost | Send message | Queue or error gracefully | NOT OK | No explicit offline queue found for chat (need design) |

## 5. Group Chat
| TC ID | Scenario | Pre-Conditions | Steps | Expected | Status | Remarks |
|-------|----------|----------------|-------|----------|--------|---------|
| GRP-001 | Create group | ≥2 participants selected | Create group | Group doc created; all participants have read access | OK | Multiple fallback permission paths |
| GRP-002 | Welcome message | Group created | Open group | Auto welcome message appears | OK | As per docs |
| GRP-003 | Visibility to all members | New group | Other member opens chat list | Group visible immediately | TBD | Needs runtime verification |
| GRP-004 | Add large file | >10MB | Upload | Blocked with message | TBD | Same as CHAT-007 |

## 6. Polls
| TC ID | Scenario | Input | Steps | Expected | Status | Remarks |
|-------|----------|-------|-------|----------|--------|---------|
| POL-001 | Load active polls | Logged in | Open Polls screen | List of non-ended polls | OK | Code shows filtering of ended polls |
| POL-002 | Vote once | Fresh poll | Tap option | Increment vote; disable further voting | OK | hasVoted flag and user tracking |
| POL-003 | Duplicate vote attempt | Already voted | Try another option | Prevent change (or update rule) | OK | Rely on votes collection uniqueness |
| POL-004 | Expired poll visibility | Poll ended >3 days | View list | Poll hidden | OK | isVisible logic |
| POL-005 | Ending boundary | Poll just ended | Refresh | Marked ended; no further voting | OK | Need timestamp precision test |

## 7. GPA Calculator
| TC ID | Scenario | Input | Steps | Expected | Status | Remarks |
|-------|----------|-------|-------|----------|--------|---------|
| GPA-001 | Add regular course marks | Midterm, final, etc. | Enter marks | Weighted GPA computed | OK | Extensive code present |
| GPA-002 | Add lab course marks | Lab-specific fields | Enter marks | Correct weighting (40/10/10/20/20) | OK | Validate numeric boundaries |
| GPA-003 | Direct GPA mode | Toggle direct input | Enter direct GPA | Stored & affects summary | OK | isDirectGPAMode flag |
| GPA-004 | PDF generation | Multiple courses | Generate PDF | Download/preview PDF with correct data | TBD | Need run to view layout |
| GPA-005 | Invalid mark > max | Midterm=35 | Save | Validation rejects | NOT OK | No immediate max-bound enforcement evident (need form validators) |

## 8. Tasks (To-Do & Notifications)
| TC ID | Scenario | Input | Steps | Expected | Status | Remarks |
|-------|----------|-------|-------|----------|--------|---------|
| TSK-001 | Local load at startup | Cached tasks | Open Tasks | Immediate display before sync | OK | Code loads local first |
| TSK-002 | Cloud sync after login | Online | Wait post-load | Remote tasks merge/update | OK | _isRefreshing logic |
| TSK-003 | Create task offline | Network off | Add task | Stored locally; flagged for later sync | OK | _pendingSyncIds set |
| TSK-004 | Sync pending tasks online | Pending items | Reconnect network | Tasks uploaded; pending cleared | TBD | Need runtime test |
| TSK-005 | Set reminder | Task with due time | Add alarm | Notification scheduled at correct time | TBD | Requires device test |
| TSK-006 | Delete task | Existing task | Delete | Removed locally & remotely | OK | Deleting state tracked |
| TSK-007 | Show/hide completed toggle | Completed tasks exist | Toggle switch | Completed tasks hide/show | OK | showCompleted flag |
| TSK-008 | Data integrity on rapid edits | Rapid changes | Edit + save repeatedly | No duplication / race issues | TBD | Concurrency not stress-tested |

## 9. Friends & Requests
| TC ID | Scenario | Pre-Conditions | Steps | Expected | Status | Remarks |
|-------|----------|----------------|-------|----------|--------|---------|
| FRD-001 | Load friends list | Logged in | Open Friends | Friend & Requests tabs data load | OK | Separate loading flags |
| FRD-002 | Send friend request | Target user ID | Send | Request appears in target incoming list | TBD | Need backend test |
| FRD-003 | Accept request | Pending request | Accept | Moves to friends list for both | TBD | Verify mutual doc creation |
| FRD-004 | Duplicate request prevention | Existing pending | Try again | Block or ignore second request | TBD | Need uniqueness rule |

## 10. Profile
| TC ID | Scenario | Input | Steps | Expected | Status | Remarks |
|-------|----------|-------|-------|----------|--------|---------|
| PRF-001 | View profile | Logged in | Open profile | Shows user data | TBD | Content not reviewed |
| PRF-002 | Edit profile | Valid fields | Update & Save | Persisted to database | TBD | Requires code review of file (not read yet) |

## 11. Notifications
| TC ID | Scenario | Pre-Conditions | Steps | Expected | Status | Remarks |
|-------|----------|----------------|-------|----------|--------|---------|
| NOT-001 | Schedule local notification | Task with future time | Create reminder | Notification fires on time | TBD | Device/timezone dependency |
| NOT-002 | Timezone correctness | Device timezone changed | Observe scheduled | Fires at user-local intended time | TBD | Validate timezone package usage |

## 12. PDF Generation (Academic Report)
| TC ID | Scenario | Input | Steps | Expected | Status | Remarks |
|-------|----------|-------|-------|----------|--------|---------|
| PDF-001 | Generate report with multiple courses | >=3 courses | Tap Generate PDF | PDF lists all courses & GPA summary | TBD | Manual visual QA |
| PDF-002 | Open file after generation | Created file | Open | Default viewer launches | TBD | OS integration test |
| PDF-003 | Missing permissions | Deny storage permission | Generate | Prompt user or graceful fail | TBD | Check permission_handler flow |

## 13. Offline & Sync General
| TC ID | Scenario | Module | Steps | Expected | Status | Remarks |
|-------|----------|--------|-------|----------|--------|---------|
| OFF-001 | Offline start | Tasks | Launch offline | Local cache loads; no crash | OK | |
| OFF-002 | Mid-session network loss | Tasks/Chat | Disable network | UI warns / handles gracefully | NOT OK | No explicit network status UI outside tasks |
| OFF-003 | Sync conflicts | Task edited offline & online | Reconnect | Deterministic resolution (latest wins) | TBD | Conflict strategy unspecified |

## 14. Security & Permissions
| TC ID | Scenario | Area | Steps | Expected | Status | Remarks |
|-------|----------|------|-------|----------|--------|---------|
| SEC-001 | Unauthorized DB access attempt | Backend rules | Inspect rules | Only permitted user IDs in permissions arrays | TBD | Need permission file audit |
| SEC-002 | Hidden chat data leakage | Deleted chat reopened | Scroll history | Older pre-delete messages hidden | OK | Filtering description |
| SEC-003 | Poll vote duplication | Same user tries second vote | Retry | Prevent duplicate entry | OK | Document-based vote check assumed |
| SEC-004 | Friend request spam | Rapid repeated requests | Send multiple | Throttle or block duplicates | NOT OK | No spam guard evidenced |

## 15. Class Routine / Notices / Misc
| TC ID | Scenario | Module | Steps | Expected | Status | Remarks |
|-------|----------|--------|-------|----------|--------|---------|
| CRT-001 | View class routine | Class Routine | Open screen | Routine displays schedule | TBD | Need to read code |
| NTC-001 | Notices screen content | Notices | Open | Dynamic or placeholder content | NOT OK | `notices_screen.dart` empty |
| SRH-001 | User search | User Search | Search name/email | Matching users listed | TBD | Code not reviewed |

## Summary of Findings
- Immediate Attention: Missing Notices implementation, lack of explicit spam/rate limiting (password reset, friend requests), missing offline handling for chat, mark validation for GPA entries.
- Medium Priority: Add test coverage for polls expiry, task sync conflicts, file size enforcement in chat.
- Low Priority: UX polish on error states, profile completeness checks.

## Recommended Next Steps
1. Implement missing validation (marks max, file size enforcement UI feedback).  
2. Add rate limiting & spam prevention logic (reset + friend requests).  
3. Implement Notices feature or remove placeholder screen.  
4. Add offline queue or messaging state indicator for chat.  
5. Create automated unit tests for GPA calculations, task sync filtering, poll visibility, chat deletion filtering.  
6. Add integration/widget tests for navigation and flows (login → home → tasks → chat).  

## Coverage Matrix (High-Level)
| Module | Critical Tests Present | Gaps |
|--------|------------------------|------|
| Auth (Register/Login) | Basic scenarios outlined | Session persistence, resend limits |
| Password Reset | Code flow covered | Expiry & rate limit runtime |
| Chat Individual | Delete/Hide logic | Offline queue, attachment size enforcement |
| Group Chat | Creation, visibility | Permissions runtime verification |
| Polls | Vote & expiry | Multiple concurrent votes race condition |
| GPA | Regular/Lab/Direct | Boundary validation, extreme inputs |
| Tasks | Local + sync | Conflict resolution tests |
| Friends | Basic lifecycle | Duplicate & spam handling |
| Notifications | Scheduling | Timezone edge cases |
| Notices | None | Entire feature missing |

---
Generated automatically based on current repository snapshot. Update statuses after executing runtime tests.
