'use strict';
const {createRenderer}=require('./adapter.cjs');
const {createCanonicalValidator}=require('./canonical-state.cjs');

module.exports=createRenderer({
  validateState:createCanonicalValidator(process.env.ITORAH_PUSH_ROOT)
});
