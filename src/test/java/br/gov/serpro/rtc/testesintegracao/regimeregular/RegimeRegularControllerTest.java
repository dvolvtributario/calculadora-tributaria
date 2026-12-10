package br.gov.serpro.rtc.testesintegracao.regimeregular;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.webmvc.test.autoconfigure.AutoConfigureMockMvc;
import org.springframework.http.MediaType;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.context.TestPropertySource;
import org.springframework.test.web.servlet.MockMvc;

/**
 * Testes de integração do repasse para a API do regime regular, sem ela em execução:
 * a resposta tem de ser um 503 claro, e a sigla da UF é validada antes do repasse.
 */
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("testes")
@TestPropertySource(properties = {
        "regime-regular.url=http://127.0.0.1:1/api",
        "regime-regular.connect-timeout=1s",
        "regime-regular.read-timeout=1s" })
class RegimeRegularControllerTest {

    private static final String ENDPOINT = "/calculadora/regime-regular";

    @Autowired
    private MockMvc mockMvc;

    @Test
    void deveResponder503QuandoARegimeRegularNaoResponde() throws Exception {
        mockMvc.perform(post(ENDPOINT + "/calculo").contentType(MediaType.APPLICATION_JSON).content("{\"itens\":[]}"))
                .andExpect(status().isServiceUnavailable())
                .andExpect(jsonPath("$.title").value("Regime regular indisponível"));
    }

    @Test
    void deveResponder503NaListaDeUfsQuandoARegimeRegularNaoResponde() throws Exception {
        mockMvc.perform(get(ENDPOINT + "/ufs")).andExpect(status().isServiceUnavailable());
    }

    @Test
    void deveRecusarSiglaDeUfInvalidaSemRepassar() throws Exception {
        mockMvc.perform(get(ENDPOINT + "/ufs/municipios").param("siglaUf", "S P&x=1"))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.title").value("Sigla da UF inválida"));
    }

    @Test
    void deveResponder503NaConsultaDeNcmQuandoARegimeRegularNaoResponde() throws Exception {
        mockMvc.perform(get(ENDPOINT + "/ncm").param("ncm", "22030000").param("data", "2027-01-01"))
                .andExpect(status().isServiceUnavailable());
    }

    @Test
    void deveRecusarNcmOuDataInvalidosSemRepassar() throws Exception {
        mockMvc.perform(get(ENDPOINT + "/ncm").param("ncm", "2203&x=1").param("data", "2027-01-01"))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.title").value("Parâmetros inválidos"));
        mockMvc.perform(get(ENDPOINT + "/ncm").param("ncm", "22030000").param("data", "01/01/2027"))
                .andExpect(status().isBadRequest());
    }
}
