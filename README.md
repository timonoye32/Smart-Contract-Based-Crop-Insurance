# 🌾 Smart Contract-Based Crop Insurance

A decentralized crop insurance platform built on Stacks blockchain using Clarity smart contracts. This system provides automated insurance payouts based on weather conditions and crop yield data from integrated oracles.

## 🚀 Features

- **🏛️ Decentralized Insurance**: Create and manage crop insurance policies on-chain
- **🌤️ Weather-Based Claims**: Automatic payouts triggered by adverse weather conditions
- **📊 Yield-Based Claims**: Compensation for poor crop yields based on oracle data
- **🔮 Oracle Integration**: Real-time weather and yield data integration
- **💰 Premium Pool Management**: Automated premium collection and payout distribution
- **👨‍🌾 Farmer Dashboard**: Track policies and submit claims easily

## 📋 Contract Functions

### Public Functions

#### `create-policy`
Create a new crop insurance policy
```clarity
(create-policy crop-type coverage-amount premium duration-blocks location min-yield-threshold max-weather-damage-threshold)
```

#### `file-claim`
Submit an insurance claim for weather or yield damage
```clarity
(file-claim policy-id claim-type)
```

#### `submit-oracle-data`
Submit weather and yield data (oracle only)
```clarity
(submit-oracle-data location temperature rainfall yield-data weather-damage-score)
```

#### `cancel-policy`
Cancel an active policy and receive partial refund
```clarity
(cancel-policy policy-id)
```

### Read-Only Functions

#### `get-policy`
Retrieve policy details by ID
```clarity
(get-policy policy-id)
```

#### `get-farmer-policies`
Get all policies for a specific farmer
```clarity
(get-farmer-policies farmer-address)
```

#### `get-oracle-data`
Retrieve oracle data for location and block height
```clarity
(get-oracle-data location block-height)
```

## 🛠️ Usage Instructions

### 1. Deploy Contract
```bash
clarinet deploy
```

### 2. Create Insurance Policy
```bash
clarinet console
```
```clarity
(contract-call? .Smart-Contract-Based-Crop-Insurance create-policy 
  "corn" 
  u1000000 
  u50000 
  u1000 
  "Iowa-Farm-001" 
  u75 
  u60)
```

### 3. Submit Oracle Data (Oracle Only)
```clarity
(contract-call? .Smart-Contract-Based-Crop-Insurance submit-oracle-data 
  "Iowa-Farm-001" 
  u85 
  u20 
  u60 
  u70)
```

### 4. File Insurance Claim
```clarity
(contract-call? .Smart-Contract-Based-Crop-Insurance file-claim u1 "weather")
```

## 🎯 Claim Types

- **"weather"**: Claims based on weather damage scores exceeding thresholds
- **"yield"**: Claims based on crop yields falling below minimum thresholds

## 💡 Payout Calculation

### Weather Claims
- Triggered when weather damage score ≥ max threshold
- Payout: 80% of coverage amount

### Yield Claims  
- Triggered when actual yield ≤ minimum threshold
- Payout: Proportional to yield deficit (up to 100% coverage)

## 🔐 Security Features

- **Owner Controls**: Contract owner manages oracle addresses and excess funds
- **Policy Validation**: Comprehensive checks for policy status and eligibility
- **Fund Management**: Automated premium collection and secure payout distribution
- **Oracle Authentication**: Only authorized oracles can submit data

## 📊 Error Codes

- `u100`: Unauthorized access
- `u101`: Policy not found
- `u102`: Policy expired
- `u103`: Policy already exists
- `u104`: Insufficient premium
- `u105`: Claim already processed
- `u106`: Invalid oracle data
- `u107`: Policy not active
- `u108`: Insufficient funds

## 🧪 Testing

Run the test suite:
```bash
clarinet test
```

## 📈 Future Enhancements

- Multi-oracle consensus mechanisms
- Dynamic premium pricing based on risk assessment
- Integration with satellite imagery for yield verification
- Support for multiple crop types and regions
- Governance token for decentralized decision making

## 🤝 Contributing

1. Fork the repository
2. Create your feature branch
3. Commit your changes
4. Push to the branch
5. Create a Pull Request

## 📄 License

This project is licensed under the MIT License.
```

**Git Commit Message:**
```
feat: implement smart contract-based crop insurance with oracle integration
```

**GitHub Pull Request Title:**
```
🌾 Add Smart Contract-Based Crop Insurance System
```

**GitHub Pull Request Description:**
```
## Summary
This PR introduces a comprehensive smart contract-based crop insurance system built on Stacks blockchain using Clarity.

##
