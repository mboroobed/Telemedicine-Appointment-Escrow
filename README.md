# 🏥 Telemedicine Appointment Escrow

A secure escrow smart contract for telemedicine appointments built on the Stacks blockchain. Payments are held in escrow until patients confirm appointment completion, ensuring trust between patients and healthcare providers.

## 🚀 Features

- 💰 **Escrow Payment System**: Funds are locked until appointment completion
- ⏰ **Time-Based Protection**: Automatic refunds for expired appointments
- 🔒 **Secure Transactions**: Patient-controlled completion confirmation
- 📱 **Simple Integration**: Easy-to-use public functions
- 🏥 **Healthcare Focused**: Designed specifically for telemedicine workflows

## 📋 Core Functions

### 🆕 Create Appointment
```clarity
(create-appointment provider amount duration-blocks)
```
- Patient creates appointment and deposits payment
- Funds are locked in escrow until completion or expiry

### ✅ Confirm Completion
```clarity
(confirm-completion appointment-id)
```
- Patient confirms appointment was completed
- Releases payment to healthcare provider

### ❌ Cancel Appointment
```clarity
(cancel-appointment appointment-id)
```
- Patient cancels before expiry
- Refunds payment back to patient

### ⏱️ Claim Expired Funds
```clarity
(claim-expired appointment-id)
```
- Refund for appointments that expired without completion

## 🔍 Read-Only Functions

- `get-appointment`: View appointment details
- `get-escrow-balance`: Check escrowed amount
- `is-appointment-active`: Verify appointment status
- `get-next-appointment-id`: Get next available ID

## 🏗️ Quick Start

1. **Deploy Contract**
   ```bash
   clarinet deploy
   ```

2. **Create Appointment**
   ```clarity
   (contract-call? .telemedicine-escrow create-appointment 'SP1... u1000000 u144)
   ```

3. **Confirm Completion**
   ```clarity
   (contract-call? .telemedicine-escrow confirm-completion u1)
   ```

## 🔐 Security Features

- **Patient Authorization**: Only patients can confirm/cancel their appointments
- **Time Protection**: Expired appointments automatically become refundable
- **State Validation**: Prevents double-spending and invalid state transitions
- **Escrow Safety**: Funds are held securely by the contract

## 📊 Appointment States

| State | Description |
|-------|-------------|
| `pending` | Active appointment, payment in escrow |
| `completed` | Patient confirmed, payment released |
| `cancelled` | Patient cancelled, refund processed |
| `expired` | Time expired, eligible for refund |

## 💡 Use Cases

- 🩺 **Telemedicine Consultations**
- 🧠 **Mental Health Sessions**
- 💊 **Prescription Reviews**
- 🏃 **Fitness Coaching**
- 📚 **Health Education Sessions**

## ⚡ Technical Details

- **Blockchain**: Stacks
- **Language**: Clarity
- **Token**: STX
- **Block Time**: ~10 minutes
- **Security**: Built-in overflow protection

---

Built with ❤️ for secure healthcare transactions on Stacks
