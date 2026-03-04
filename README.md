<p align="center">
  <img src="assets/icon/icon.png" alt="UniBuddy Logo" width="120" height="120"/>
</p>

<h1 align="center">🎓 UniBuddy</h1>

<p align="center">
  <strong>Your Ultimate University Companion App</strong>
</p>

<p align="center">
  <a href="#features">Features</a> •
  <a href="#screenshots">Screenshots</a> •
  <a href="#slides">Slides</a> •
  <a href="#tech-stack">Tech Stack</a> •
  <a href="#installation">Installation</a> •
  <a href="#architecture">Architecture</a> •
  <a href="#contributing">Contributing</a>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Flutter-3.x-blue?logo=flutter" alt="Flutter"/>
  <img src="https://img.shields.io/badge/Dart-3.x-0175C2?logo=dart" alt="Dart"/>
  <img src="https://img.shields.io/badge/Backend-Appwrite-F02E65?logo=appwrite" alt="Appwrite"/>
  <img src="https://img.shields.io/badge/Platform-Android%20%7C%20iOS%20%7C%20Web-green" alt="Platform"/>
  <img src="https://img.shields.io/badge/License-MIT-yellow" alt="License"/>
</p>

---

## 📖 Overview

**UniBuddy** is a comprehensive, feature-rich mobile application designed specifically for university students. It combines essential academic tools with social features to create an all-in-one campus companion that helps students manage their academic life, connect with peers, and stay organized.

Built with Flutter and powered by Appwrite backend, UniBuddy offers a seamless cross-platform experience with real-time synchronization, offline support, and beautiful modern UI.

---

## ✨ Features

### 📊 GPA Calculator
<table>
<tr>
<td width="60%">

- **Marks-Based Calculation** - Input midterm, final, attendance, class tests & assignments
- **Lab Course Support** - Specialized fields for performance, lab reports & projects
- **Direct GPA Mode** - Manually enter GPA for courses with known grades
- **Multi-Semester Tracking** - Save and manage multiple semesters
- **CGPA Calculation** - Automatic cumulative GPA across all semesters
- **PDF Export** - Generate professional grade reports
- **Cloud Sync** - Your data syncs across devices

</td>
<td width="40%">

```
📈 Grade Scale
90-100% → A+ (4.00)
85-89%  → A  (3.75)
80-84%  → A- (3.50)
75-79%  → B+ (3.25)
...
```

</td>
</tr>
</table>

### 💬 Real-Time Chat System
<table>
<tr>
<td>

| Feature | Description |
|---------|-------------|
| 🔄 **Real-time Messaging** | Instant message delivery with Appwrite Realtime |
| 📸 **Media Sharing** | Send images and files in conversations |
| ✅ **Read Receipts** | See when messages are delivered & read |
| 👥 **Group Chats** | Create groups with multiple participants |
| 🔍 **User Search** | Find and connect with other students |
| 🗑️ **Smart Delete** | Delete chats with intelligent message filtering |
| 👻 **Hide/Unhide** | Organize conversations with hidden tab |
| 🔔 **Notifications** | Never miss a message |

</td>
</tr>
</table>

### 📅 Class Routine Manager
- **Weekly Schedule View** - Organized by days with time slots
- **Quick Add Classes** - Easy form to add course, room & time
- **Color-Coded Display** - Visual distinction between subjects
- **Offline Access** - Cached locally for offline viewing
- **PDF Export** - Print your weekly schedule
- **Cloud Backup** - Sync routine across devices

### ✅ Task Management
<table>
<tr>
<td width="50%">

**Organization**
- Create, edit & delete tasks
- Mark tasks as complete/incomplete
- Show/hide completed tasks
- Swipe gestures for quick actions
- Undo deleted tasks

</td>
<td width="50%">

**Smart Features**
- 🔔 **Task Alarms** - Set reminders
- ⏰ **Local Notifications** - Timezone-aware alerts
- ☁️ **Cloud Sync** - Sync with Appwrite
- 📴 **Offline Support** - Works without internet
- 🔄 **Auto-Retry** - Syncs when back online

</td>
</tr>
</table>

### 📝 Cover Page Generator
Generate professional academic cover pages for assignments & lab reports:
- **Customizable Template** - Purple-accented modern design
- **University Branding** - Add custom university logo
- **Auto-Generated PDF** - High-quality A4 output
- **All Fields Included**:
  - Assignment/Lab Report title
  - Course title & code
  - Student name, ID, batch
  - Faculty name & designation
  - Submission date
  - University name

### 📊 Polls System
- **Create Polls** - Multiple choice questions
- **Timed Voting** - Set poll expiration
- **Live Results** - Real-time vote counts
- **Anonymous Voting** - Privacy preserved
- **Auto-Archive** - Expired polls hidden after 3 days

### 👥 Friends & Social
- **Friend Requests** - Send & accept friend invitations
- **Friends List** - Manage your connections
- **Profile Discovery** - Search for other students
- **Quick Chat** - Start conversations from friend list

### 👤 User Profile
- **Profile Picture** - Upload custom avatar
- **Username System** - Unique usernames for discovery
- **Account Management** - Update name & details
- **Secure Logout** - Clear session data

### 🔐 Authentication & Security
<table>
<tr>
<td>

| Feature | Description |
|---------|-------------|
| 📧 **Email/Password** | Traditional authentication |
| 👤 **Username Login** | Login with username or email |
| 🔑 **Password Reset** | Email-based reset with 6-digit codes |
| ✉️ **Email Verification** | Secure account verification |
| 💾 **Remember Me** | Save credentials locally |
| 🔒 **Secure Session** | Appwrite-managed sessions |

</td>
</tr>
</table>

---

## 🛠️ Tech Stack

### Frontend
| Technology | Purpose |
|------------|---------|
| ![Flutter](https://img.shields.io/badge/Flutter-02569B?logo=flutter&logoColor=white) | Cross-platform UI framework |
| ![Dart](https://img.shields.io/badge/Dart-0175C2?logo=dart&logoColor=white) | Programming language |
| **Material Design 3** | Modern UI components |
| **Poppins Font** | Clean typography |

### Backend & Services
| Technology | Purpose |
|------------|---------|
| ![Appwrite](https://img.shields.io/badge/Appwrite-F02E65?logo=appwrite&logoColor=white) | Backend-as-a-Service |
| **Appwrite Databases** | Data storage & queries |
| **Appwrite Realtime** | Live subscriptions |
| **Appwrite Storage** | File & image storage |
| **Appwrite Functions** | Serverless logic |
| **Appwrite Auth** | User authentication |

### Key Packages
```yaml
dependencies:
  appwrite: ^17.0.0         # Backend SDK
  app_links: ^3.4.5         # Deep linking
  pdf: ^3.10.4              # PDF generation
  printing: ^5.11.0         # Print & preview
  flutter_local_notifications: ^17.1.2  # Local alerts
  timezone: ^0.9.2          # Timezone handling
  shared_preferences: ^2.2.2 # Local storage
  intl: ^0.19.0             # Internationalization
  path_provider: ^2.1.0     # File paths
  file_selector: ^1.0.3     # File picking
  permission_handler: ^11.0.1 # Permissions
```

---

## 📱 Screenshots

<p align="center">
  <img src="screenshots/app_preview.png" alt="UniBuddy App Screenshots" width="100%"/>
</p>

<p align="center">
  <b>Login Screen</b> • <b>Home Screen</b> • <b>Profile Screen</b>
</p>

| Screen | Features |
|--------|----------|
| 🔐 **Login** | Email/password authentication, Remember me, Forgot password |
| 🏠 **Home** | Quick access to Tasks, Class Routine, CGPA Calc, Cover Page, Chat, Polls |
| 👤 **Profile** | Edit profile, Privacy policy, Settings, Invite friends, Logout |

---

## 🎬 Slides

<p align="center">
  <a href="https://tinyurl.com/unibuddyapk">
    <img src="https://img.shields.io/badge/📊_View_Presentation-4285F4?style=for-the-badge&logo=google-slides&logoColor=white" alt="View Slides"/>
  </a>
</p>

> 📽️ **Project Presentation:** A comprehensive walkthrough of UniBuddy's features, architecture, and demo.
>
> [🔗 Click here to view the presentation slides](https://tinyurl.com/unibuddyapk)

---

## 🚀 Installation

### Prerequisites
- Flutter SDK (3.x or higher)
- Dart SDK (3.x or higher)
- Android Studio / VS Code
- Appwrite instance (self-hosted or cloud)

### Setup Steps

1. **Clone the repository**
   ```bash
   git clone https://github.com/fardinhossain/Unibuddy_app.git
   cd Unibuddy_app
   ```

2. **Install dependencies**
   ```bash
   flutter pub get
   ```

3. **Configure Appwrite**
   
   Update the Appwrite configuration in `lib/main.dart`:
   ```dart
   Client client = Client()
       .setEndpoint('YOUR_APPWRITE_ENDPOINT')
       .setProject('YOUR_PROJECT_ID');
   ```

4. **Set up Appwrite Database**
   
   Create the following collections in your Appwrite console:
   - `profiles` - User profiles
   - `conversations` - Chat conversations
   - `messages` - Chat messages
   - `tasks` - User tasks
   - `class_routines` - Class schedules
   - `courses` - GPA courses
   - `semesters` - GPA semesters
   - `polls` - Poll questions
   - `poll_votes` - Poll votes
   - `friend_requests` - Friend requests
   - `friendships` - Friend connections
   - `password_reset_codes` - Reset tokens

5. **Run the app**
   ```bash
   # Android
   flutter run -d android
   
   # iOS
   flutter run -d ios
   
   # Web
   flutter run -d chrome
   ```

---

## 🏗️ Architecture

```
lib/
├── main.dart                    # App entry point & routing
├── models/
│   └── task.dart                # Task data model
├── screens/
│   ├── splash_screen.dart       # App loading screen
│   ├── login_screen.dart        # Authentication
│   ├── register_dialog.dart     # User registration
│   ├── forgot_password_dialog.dart
│   ├── reset_password_screen.dart
│   ├── verify_email_screen.dart
│   ├── home_screen.dart         # Main navigation hub
│   ├── profile_screen.dart      # User profile
│   ├── gpa_calculator_screen.dart
│   ├── tasks_screen.dart        # Task management
│   ├── class_routine_screen.dart
│   ├── chat_list_screen.dart    # Chat list
│   ├── individual_chat_screen.dart
│   ├── user_search_screen.dart
│   ├── friends_screen.dart
│   ├── polls_screen.dart
│   └── cover_page_screen.dart
├── services/
│   ├── appwrite_holder.dart     # Appwrite client singleton
│   ├── appwrite_ids.dart        # Database/collection IDs
│   ├── notification_service.dart
│   ├── password_reset_service.dart
│   ├── chat_deletion_service.dart
│   ├── pdf_generator.dart
│   └── task_storage.dart
└── widgets/
    └── task_alarm_dialog.dart
```

### Key Design Patterns
- **Singleton Pattern** - AppwriteHolder for client management
- **Service Layer** - Separated business logic from UI
- **Local-First** - Offline support with cloud sync
- **Realtime Subscriptions** - Live data updates

---

## 🔧 Appwrite Functions

The app uses serverless functions for backend operations:

| Function | Purpose |
|----------|---------|
| `send-reset-email` | Send password reset emails with verification codes |
| `apply-reset-password` | Verify code and update user password |
| `delete-conversation` | Clean up conversation data |

---

## 🌐 Deep Linking

UniBuddy supports deep links for password reset:
```
unibuddy://reset?userId=xxx&secret=xxx
```

---

## 📋 Roadmap

- [ ] Push notifications via Firebase/OneSignal
- [ ] Dark mode support
- [ ] Study group features
- [ ] Campus events calendar
- [ ] Course material sharing
- [ ] AI-powered study assistant
- [ ] Attendance tracker
- [ ] Exam schedule reminders

---

## 🤝 Contributing

Contributions are welcome! Please feel free to submit a Pull Request.

1. Fork the project
2. Create your feature branch (`git checkout -b feature/AmazingFeature`)
3. Commit your changes (`git commit -m 'Add some AmazingFeature'`)
4. Push to the branch (`git push origin feature/AmazingFeature`)
5. Open a Pull Request

---

## 📄 License

This project is licensed under the MIT License - see the [LICENSE](LICENSE) file for details.

---

## 👨‍💻 Author

MD Fardin Hossain
- GitHub: [@fardinhossain](https://github.com/fardinhossain)
- LinkedIn: [fardinhossain1427](https://linkedin.com/in/fardinhossain1427)

---

<p align="center">
  Made with ❤️ for university students everywhere
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Built%20with-Flutter-blue?logo=flutter" alt="Built with Flutter"/>
  <img src="https://img.shields.io/badge/Powered%20by-Appwrite-F02E65?logo=appwrite" alt="Powered by Appwrite"/>
</p>
