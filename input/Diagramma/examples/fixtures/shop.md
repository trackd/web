# Orders

```mermaid
flowchart LR
    Cart --> Paid --> Sent
```

Who talks to whom:

```mermaid
sequenceDiagram
    Shop->>Bank: Pay 20
    Bank-->>Shop: Done
```
