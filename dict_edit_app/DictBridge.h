#ifndef DictBridge_h
#define DictBridge_h

#include "dict.hpp"

using DictObjectOptional = std::optional<vops::DictO>;
using DictVectorOptional = std::optional<vops::DictV>;
using DictStringOptional = std::optional<std::string>;
using DictNumOptional = std::optional<int64_t>;
using DictBoolOptional = std::optional<bool>;
using DictDoubleOptional = std::optional<double>;

inline vops::DictG dictString(const std::string &s) { return vops::DictG(s); }
inline vops::DictG dictNumber(int64_t n) { return vops::DictG(n); }
inline vops::DictG dictBool(bool b) { return vops::DictG(b); }
inline vops::DictG dictDouble(double d) { return vops::DictG(d); }
inline vops::DictG dictObject(const vops::DictO &o) { return vops::DictG(o); }
inline vops::DictG dictVector(const vops::DictV &v) { return vops::DictG(v); }
inline vops::DictG dictEmptyObject() { return vops::DictG(vops::DictO{}); }
inline vops::DictG dictEmptyVector() { return vops::DictG(vops::DictV{}); }
inline vops::DictG dictAppend(const vops::DictV &v, const vops::DictG &element) {
  vops::DictV copy(v);
  copy.push_back(element);
  return vops::DictG(copy);
}

inline int64_t dictVectorCount(const vops::DictV &v) { return static_cast<int64_t>(v.size()); }

inline vops::DictO dictInsertMember(const vops::DictO &obj, const std::string &key, const vops::DictG &value) {
  vops::DictO result;
  for (const auto &entry : obj) {
    if (entry.first != key) {
      result.insert(entry.first, entry.second);
    }
  }
  result.insert(key, value);
  return result;
}

inline vops::DictO dictRenameKey(const vops::DictO &obj, const std::string &oldKey, const std::string &newKey) {
  vops::DictO result;
  for (const auto &entry : obj) {
    result.insert(entry.first == oldKey ? newKey : entry.first, entry.second);
  }
  return result;
}

inline vops::DictO dictRemoveKey(const vops::DictO &obj, const std::string &key) {
  vops::DictO result;
  for (const auto &entry : obj) {
    if (entry.first != key) {
      result.insert(entry.first, entry.second);
    }
  }
  return result;
}

inline vops::DictV dictRemoveElement(const vops::DictV &v, size_t index) {
  vops::DictV result;
  for (size_t i = 0; i < v.size(); ++i) {
    if (i != index) {
      result.push_back(v[i]);
    }
  }
  return result;
}

#endif
