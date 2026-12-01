/* Solarpunk Commons competency vocabulary and compact character-sheet renderer. */
window.COMPETENCIES = [
 {key:'promoter',name:'Promoter',icon:'📣',description:'Spreading the word and growing the movement.'},
 {key:'initiator',name:'Initiator',icon:'✳',description:'Starting things that did not exist before.'},
 {key:'contributor',name:'Contributor',icon:'↗',description:'Giving time, resources and support to collective efforts.'},
 {key:'maker',name:'Maker',icon:'⌁',description:'Making, designing and experimenting with practical alternatives.'},
 {key:'teacher',name:'Teacher',icon:'⌂',description:'Sharing knowledge and helping others develop capabilities.'}
];
window.renderCompetencies = function(scores={}, options={}) {
 const attrs=window.COMPETENCIES;
 const total=attrs.reduce((n,a)=>n+(Number(scores[a.key])||0),0);
 return `<section class="competency-sheet"><div class="competency-heading"><div><p class="eyebrow">CHARACTER ATTRIBUTES</p><h2>Ways of contributing</h2></div><div class="competency-total"><strong>${total}</strong><small>POINTS</small></div></div><div class="competency-grid">${attrs.map(a=>{const n=Math.max(0,Number(scores[a.key])||0);return `<article class="competency-item"><div class="competency-icon" aria-hidden="true">${a.icon}</div><div class="competency-copy"><div class="competency-name"><strong>${a.name}</strong><b>${n}</b></div><div class="competency-track"><span style="width:${Math.min(100,n*5)}%"></span></div>${options.descriptions?`<small>${a.description}</small>`:''}</div></article>`}).join('')}</div></section>`;
};
