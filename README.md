
## Overview

This smart contract provides transparent tracking of agricultural products as they move through different stages of the supply chain. Each batch of produce is registered with detailed information and updated as it transitions between locations and handlers.

## Core Features

### Produce Registration
- Farmers can register new produce batches with harvest details
- Each batch receives a unique identifier
- Records include product type, quantity, harvest date, and quality grade

### Supply Chain Tracking
- Track movement from farm to storage facilities
- Monitor transfers to market locations
- Record handler changes at each stage
- Timestamp all movements for accountability

### Quality Management
- Initial quality assessment at harvest
- Quality updates at storage checkpoints
- Temperature and condition monitoring
- Spoilage detection and reporting

### Verification System
- Authorized inspectors can verify produce authenticity
- Quality certification at each stage
- Compliance checks for storage conditions
- Market readiness verification

## Data Tracked

- Batch identification and product details
- Origin farm and farmer information
- Current location and handler
- Quality metrics and condition status
- Movement history and timestamps
- Storage duration and conditions
- Market availability status

## Access Control

- Farmers: Register and update their produce
- Storage operators: Record receipt and storage conditions
- Market vendors: Update market availability
- Inspectors: Verify quality and compliance
- Public: View produce information and history

## Benefits

- Reduces food waste through better tracking
- Enhances consumer confidence in food origin
- Provides accountability across the supply chain
- Enables quick identification of contamination sources
- Supports fair pricing based on verifiable quality
- Facilitates regulatory compliance

## Contract Architecture

The system uses a single comprehensive contract that manages all aspects of produce tracking without external dependencies. All data is stored on-chain for maximum transparency and immutability.

## Getting Started

```bash
# Check contract syntax
clarinet check

# Run tests
clarinet test

# Deploy to devnet
clarinet integrate
```

## License

MIT
