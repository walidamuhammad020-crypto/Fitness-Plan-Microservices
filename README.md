# Fitness-Plan-Microservices

**Decoupled workouts so loosely you forget leg day exists.**

## Overview

Fitness-Plan-Microservices is a blockchain-based fitness tracking system built on Stacks using Clarity smart contracts. This project demonstrates a microservices architecture for managing workout plans with a humorous twist on loosely coupled components.

## Project Description

This system consists of decoupled smart contracts that handle different aspects of fitness tracking and management. Each contract operates independently while providing specific functionality:

- **Circuit breaker patterns** for workout safety limits
- **Consistency verification** for workout repetitions
- **Distributed architecture** ensuring workout data integrity

## Smart Contracts

### 1. cardio-circuit-breaker

**Purpose**: Trips at 130 bpm to prevent progress

This contract implements a circuit breaker pattern for cardio workouts, monitoring heart rate thresholds to prevent overexertion. When the heart rate exceeds 130 beats per minute, the circuit breaker activates to protect users from pushing beyond safe limits.

**Key Features**:
- Heart rate monitoring and threshold management
- Automatic circuit breaker activation
- Workout session tracking
- Safety override mechanisms
- Historical data logging

### 2. rep-consistency-hasher

**Purpose**: Ensures every set is a unique count

This contract validates workout repetition consistency by generating unique hashes for each exercise set. It prevents duplicate rep counts and ensures accurate tracking of workout progress across sessions.

**Key Features**:
- Unique hash generation for each set
- Rep count verification
- Set-level tracking and validation
- Anti-duplication mechanisms
- Historical workout data integrity

## Architecture

The system follows a microservices architecture where each smart contract:
- Operates independently without cross-contract calls
- Maintains its own state and data structures
- Provides specific domain functionality
- Can be deployed and updated separately

## Technology Stack

- **Blockchain Platform**: Stacks
- **Smart Contract Language**: Clarity
- **Development Framework**: Clarinet
- **Testing**: Vitest
- **Version Control**: Git

## Getting Started

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) installed
- Node.js and npm
- Git

### Installation

```bash
# Clone the repository
git clone https://github.com/walidamuhammad020-crypto/Fitness-Plan-Microservices.git

# Navigate to project directory
cd Fitness-Plan-Microservices

# Install dependencies
npm install
```

### Development

```bash
# Check contract syntax
clarinet check

# Run tests
npm test

# Start local development environment
clarinet integrate
```

## Project Structure

```
Fitness-Plan-Microservices/
├── contracts/
│   ├── cardio-circuit-breaker.clar
│   └── rep-consistency-hasher.clar
├── tests/
│   ├── cardio-circuit-breaker.test.ts
│   └── rep-consistency-hasher.test.ts
├── settings/
│   ├── Devnet.toml
│   ├── Testnet.toml
│   └── Mainnet.toml
├── Clarinet.toml
├── package.json
├── tsconfig.json
├── vitest.config.js
└── README.md
```

## Testing

Run the test suite to verify contract functionality:

```bash
clarinet test
```

Or using npm:

```bash
npm test
```

## Deployment

### Devnet

```bash
clarinet integrate
```

### Testnet

```bash
clarinet publish --testnet
```

### Mainnet

```bash
clarinet publish --mainnet
```

## Contributing

1. Fork the repository
2. Create a feature branch (`git checkout -b feature/amazing-feature`)
3. Commit your changes (`git commit -m 'Add some amazing feature'`)
4. Push to the branch (`git push origin feature/amazing-feature`)
5. Open a Pull Request

## Security Considerations

- All contracts are designed to operate independently
- No cross-contract calls minimize attack surface
- Input validation implemented at every entry point
- Read-only functions for data queries
- Authorization checks on state-changing operations

## License

This project is open source and available under the MIT License.

## Contact

- GitHub: [@walidamuhammad020-crypto](https://github.com/walidamuhammad020-crypto)
- Email: walidamuhammad020@gmail.com

## Acknowledgments

Built with Clarinet and the Stacks blockchain ecosystem.

---

**Note**: This is a demonstration project. Always consult with fitness professionals before starting any workout program, and don't rely solely on smart contracts for health decisions! 🏃‍♂️💪
