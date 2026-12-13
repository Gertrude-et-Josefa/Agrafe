// Rappels par mail (Brevo) au prestataire : déclarations dont l'échéance tombe dans les 15 jours.
// Secrets Supabase (jamais dans le dépôt) : BREVO_CLE, RAPPELS_CLE, EXPEDITEUR, ADRESSE_APP.
// SUPABASE_URL et SUPABASE_SERVICE_ROLE_KEY sont fournis par Supabase.
import { createClient } from 'npm:@supabase/supabase-js@2';

type Ligne = { tache_id: string; espace: string; email: string; prenom: string; tache: string; echeance: string; client: string | null; entreprise: string | null };

const echapper = (s: string) => s.replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' })[c]!);
const jour = (d: string) => new Date(`${d}T00:00:00`).toLocaleDateString('fr-FR', { weekday: 'long', day: 'numeric', month: 'long' });

Deno.serve(async (req) => {
	if (req.headers.get('x-cle') !== Deno.env.get('RAPPELS_CLE')) return new Response('Refusé', { status: 401 });
	const sb = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!);
	const { data, error } = await sb.rpc('taches_a_rappeler');
	if (error) return new Response(error.message, { status: 500 });

	// Un mail par personne, toutes ses déclarations à venir
	const parEmail = new Map<string, Ligne[]>();
	for (const l of (data ?? []) as Ligne[]) parEmail.set(l.email, [...(parEmail.get(l.email) ?? []), l]);

	const envoyees: string[] = [];
	const app = Deno.env.get('ADRESSE_APP') ?? '';
	for (const [email, lignes] of parEmail) {
		const items = lignes
			.map((l) => `<li><strong>${echapper(l.tache)}</strong>, ${echapper([l.client, l.entreprise].filter(Boolean).join(' · '))} : ${jour(l.echeance)}</li>`)
			.join('');
		const reponse = await fetch('https://api.brevo.com/v3/smtp/email', {
			method: 'POST',
			headers: { 'api-key': Deno.env.get('BREVO_CLE')!, 'content-type': 'application/json', accept: 'application/json' },
			body: JSON.stringify({
				sender: { name: 'Agrafe', email: Deno.env.get('EXPEDITEUR') },
				to: [{ email }],
				subject: lignes.length > 1 ? `${lignes.length} déclarations à faire d'ici 15 jours` : `Déclaration à faire d'ici le ${jour(lignes[0].echeance)}`,
				htmlContent: `<p>Bonjour ${echapper(lignes[0].prenom)},</p><ul>${items}</ul>${app ? `<p><a href="${app}/accueil">Ouvrir Agrafe</a></p>` : ''}`
			})
		});
		if (reponse.ok) envoyees.push(...lignes.map((l) => l.tache_id));
	}
	// Une tâche partagée par plusieurs membres est marquée dès qu'un mail est parti
	if (envoyees.length) await sb.rpc('marquer_rappels', { p_ids: [...new Set(envoyees)] });
	return Response.json({ personnes: parEmail.size, taches: new Set(envoyees).size });
});
