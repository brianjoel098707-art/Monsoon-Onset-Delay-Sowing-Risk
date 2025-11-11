# Monsoon Onset Delay Sowing Risk

## Overview

A parametric insurance smart contract system designed to provide financial protection to farmers against delayed monsoon onset that impacts sowing operations. The system automatically triggers payouts based on meteorological data and agronomic calendar metrics.

## Problem Statement

Delayed monsoon onset poses significant risks to agricultural operations:
- **Missed Sowing Windows**: Late rainfall arrival prevents timely planting
- **Input Losses**: Seeds, fertilizers, and labor costs wasted when sowing deadlines pass
- **Yield Reduction**: Sub-optimal planting dates lead to reduced crop productivity
- **Financial Stress**: Farmers face liquidity crises without insurance coverage

## Solution

This smart contract system provides automated, transparent, and objective insurance coverage through three interconnected contracts:

### 1. Onset Oracle Contract
Monitors and validates meteorological indicators to determine monsoon onset timing:
- Rainfall accumulation patterns
- Madden-Julian Oscillation (MJO) phase signals
- El Niño-Southern Oscillation (ENSO) indicators
- Regional weather station data aggregation

### 2. Agronomic Calendar Contract
Manages crop-specific sowing requirements and deadlines:
- Critical sowing dates by crop variety
- Cultivar flexibility windows
- Regional agronomic best practices
- Planting deadline thresholds

### 3. Delay Payouts Contract
Executes automated compensation based on delay metrics:
- Escalating payout structure tied to days beyond trigger
- Premium collection and pool management
- Claim validation and processing
- Payout distribution to affected farmers

## Key Features

- **Parametric Triggers**: Objective, weather-based activation eliminates claim disputes
- **Transparent Logic**: All rules encoded on-chain for full auditability
- **Automated Execution**: No manual claim processing required
- **Scalable Design**: Supports multiple regions, crops, and coverage levels
- **Data Integrity**: Oracle-based weather data validation

## Contract Architecture

```
┌─────────────────────┐
│  Onset Oracle       │
│  - Weather data     │
│  - MJO/ENSO signals │
└──────────┬──────────┘
           │
           ▼
┌─────────────────────┐
│ Agronomic Calendar  │
│  - Sowing deadlines │
│  - Crop varieties   │
└──────────┬──────────┘
           │
           ▼
┌─────────────────────┐
│  Delay Payouts      │
│  - Payout logic     │
│  - Claims process   │
└─────────────────────┘
```

## Use Cases

1. **Smallholder Farmers**: Protection against monsoon variability
2. **Agricultural Cooperatives**: Group insurance for member farmers
3. **Microfinance Institutions**: Loan protection for agricultural lending
4. **Government Programs**: Subsidized insurance schemes

## Technical Specifications

- **Blockchain**: Stacks blockchain
- **Language**: Clarity smart contracts
- **Consensus**: Proof of Transfer (PoX)
- **Data Sources**: External weather oracle integration

## Getting Started

### Prerequisites
- Clarinet CLI installed
- Node.js and npm
- Git

### Installation

```bash
# Clone the repository
git clone https://github.com/brianjoel098707-art/Monsoon-Onset-Delay-Sowing-Risk.git

# Navigate to project directory
cd Monsoon-Onset-Delay-Sowing-Risk

# Install dependencies
npm install

# Check contract syntax
clarinet check
```

### Testing

```bash
# Run all tests
npm test

# Run specific contract tests
clarinet test tests/onset-oracle_test.ts
clarinet test tests/agronomic-calendar_test.ts
clarinet test tests/delay-payouts_test.ts
```

## Contract Deployment

The contracts are designed for deployment on:
- **Testnet**: For development and testing
- **Mainnet**: For production use

Deployment configuration files are located in `settings/` directory.

## Security Considerations

- **Access Control**: Owner-only functions for critical operations
- **Input Validation**: Comprehensive parameter checking
- **Arithmetic Safety**: Overflow protection on all calculations
- **State Management**: Immutable historical records

## Future Enhancements

- Multi-crop coverage expansion
- Integration with satellite imagery data
- Dynamic premium calculation based on risk models
- Reinsurance pool mechanisms
- Mobile app integration for farmers

## Contributing

Contributions are welcome! Please follow these guidelines:
1. Fork the repository
2. Create a feature branch
3. Write tests for new functionality
4. Ensure all tests pass with `clarinet check`
5. Submit a pull request

## License

MIT License - see LICENSE file for details

## Contact

For questions, suggestions, or partnership inquiries, please open an issue on GitHub.

## Acknowledgments

Built on Stacks blockchain using Clarity smart contract language, providing Bitcoin-level security for agricultural insurance.
