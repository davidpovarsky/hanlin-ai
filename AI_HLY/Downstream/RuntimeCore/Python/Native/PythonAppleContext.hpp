#pragma once

// Include the original target's Python.h and PythonRuntimeBridge.h first.
// A retained Python callable owns its original job ID; it cannot adopt a later
// execution's host context after the pending job has been unregistered.
#include <atomic>
#include <memory>
#include <new>
#include <string>
#include <cstdlib>
#include <cstring>

namespace HanlinPythonApple {
struct Context {
    std::string executionID;
    std::shared_ptr<std::atomic<bool>> cancellation;
};
inline constexpr const char *capsuleName = "hanlin.job.apple";

inline void destroy(PyObject *capsule) {
    PyObject *saved = PyErr_GetRaisedException();
    auto owner = static_cast<Context *>(PyCapsule_GetPointer(capsule, capsuleName));
    delete owner;
    PyErr_SetRaisedException(saved);
}

inline PyObject *invoke(PyObject *capsule, PyObject *arguments) {
    auto owner = static_cast<Context *>(PyCapsule_GetPointer(capsule, capsuleName));
    if (!owner) return nullptr;
    const char *operation = nullptr, *payload = nullptr;
    if (!PyArg_ParseTuple(arguments, "ss", &operation, &payload)) return nullptr;
    if (owner->cancellation->load()) {
        PyErr_SetString(PyExc_InterruptedError, "The original Python job was cancelled.");
        return nullptr;
    }
    char *response = nullptr;
    // Native OS work must not monopolize Python's interpreter lock. Job-owned
    // child threads retain the same sealed native callable and cancellation.
    Py_BEGIN_ALLOW_THREADS
    response = HanlinPythonInvokeApple(owner->executionID.c_str(), operation, payload);
    Py_END_ALLOW_THREADS
    if (!response) {
        PyErr_SetString(PyExc_RuntimeError, "The native Apple adapter returned no response.");
        return nullptr;
    }
    PyObject *result = PyUnicode_DecodeUTF8(response, strlen(response), "strict");
    free(response);
    return result;
}

inline PyObject *makeFunction(const std::string &executionID,
                             const std::shared_ptr<std::atomic<bool>> &cancellation) {
    Context *owner = nullptr;
    try { owner = new Context{executionID, cancellation}; }
    catch (const std::bad_alloc &) { return PyErr_NoMemory(); }
    PyObject *capsule = PyCapsule_New(owner, capsuleName, destroy);
    if (!capsule) { delete owner; return nullptr; }
    static PyMethodDef method = {"_hanlin_apple_json", invoke, METH_VARARGS, nullptr};
    PyObject *function = PyCFunction_NewEx(&method, capsule, nullptr);
    Py_DECREF(capsule);
    return function;
}
}
