        let source = """
        import { \(function) } from \(try literal(module.absoluteString));
        const compiled = await \(function)(\(input), {root: \(try literal(fileLayout.root.path))});
        const receipt = { ...compiled, executionID: \(try literal(id.uuidString.lowercased())) };
        console.log(JSON.stringify(receipt));
        process.exitCode = receipt.succeeded ? 0 : 1;
        export default receipt;
        """
