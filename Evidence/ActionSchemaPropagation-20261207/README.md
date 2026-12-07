# Action schema propagation

Status: source change; native tests NOT_RUN.

The original stored-package registration preserves action input and output schemas instead of replacing the input with an empty schema and discarding the output. The existing canonical schema codec enforces structural validity. An omitted input retains its original empty Draft2020-12 default; an omitted output stays absent. An explicitly malformed schema fails registration. Existing action IDs, normalized handlers, capabilities, and catalog ownership remain unchanged.

The original value contract is Int64 plus finite binary64. This change does not provide arbitrary decimal lexeme preservation or semantic schema validation. The new tests include an independent canonical-byte oracle for integer9007199254740993 and fraction0.125, both supported by that contract.

Four new methods are expected to expand to16 cases; none has executed. The original prepared-action bridge method is also selected because its default schema and handler path pass through the changed code. Final confirmation schema validation and actual Share acceptance remain separate work. See SOURCE-REVIEW.json for exact source hashes, test selection, limits, and remaining obligations.
